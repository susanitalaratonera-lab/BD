-- =====================================================================
--  BASES DE DATOS - PROYECTO FÓRMULA 1 (temporadas 2020-2024)
--  Jordi, Xabier y Sergio · 2º GrIA · Curso 2026/27
--
--  Script DDL: crea el esquema de la base de datos (PostgreSQL).
--  Se puede ejecutar tantas veces como se quiera: primero borra las
--  tablas si ya existen y después las vuelve a crear.
--
--  Orden de creación: una tabla se crea siempre después de las tablas
--  a las que apuntan sus claves foráneas.
-- =====================================================================

DROP TABLE IF EXISTS parada, vuelta, resultado, participa, carrera,
                     vinculacion, escuderia, piloto, competidor,
                     circuito, temporada, estado, pais CASCADE;


-- ---------------------------------------------------------------------
--  Tablas sin claves foráneas
-- ---------------------------------------------------------------------

-- País de pilotos, escuderías y circuitos (ya cargado en la BD).
CREATE TABLE pais (
    codigo      VARCHAR(3)   PRIMARY KEY,
    nombre      VARCHAR(60)  NOT NULL,
    gentilicio  VARCHAR(60)  NOT NULL
);

-- Causa del final de un piloto en una carrera (ya cargado en la BD).
CREATE TABLE estado (
    codigo       INTEGER      PRIMARY KEY,
    descripcion  VARCHAR(60)  NOT NULL
);

-- Temporada del Mundial (2020-2024).
CREATE TABLE temporada (
    año  INTEGER  PRIMARY KEY,
    CONSTRAINT temporada_rango CHECK (año BETWEEN 2020 AND 2024)
);


-- ---------------------------------------------------------------------
--  Circuitos y competidores
-- ---------------------------------------------------------------------

-- Circuito donde se disputan las carreras.
CREATE TABLE circuito (
    ref        VARCHAR(40)  PRIMARY KEY,
    nombre     VARCHAR(80)  NOT NULL,
    localidad  VARCHAR(60)  NOT NULL,
    latitud    REAL         NOT NULL,
    longitud   REAL         NOT NULL,
    altitud    INTEGER,                      -- opcional
    pais       VARCHAR(3)   NOT NULL REFERENCES pais (codigo),
    CONSTRAINT circuito_latitud  CHECK (latitud  BETWEEN -90  AND 90),
    CONSTRAINT circuito_longitud CHECK (longitud BETWEEN -180 AND 180)
);

-- Generalización: un competidor es un piloto o una escudería, nunca ambos.
-- Guarda lo que tienen en común: la referencia y la nacionalidad.
CREATE TABLE competidor (
    ref           VARCHAR(40)  PRIMARY KEY,
    nacionalidad  VARCHAR(3)   NOT NULL REFERENCES pais (codigo)
);

-- Especialización Piloto: hereda la referencia de Competidor.
CREATE TABLE piloto (
    ref               VARCHAR(40)  PRIMARY KEY REFERENCES competidor (ref),
    codigo            CHAR(3)      NOT NULL UNIQUE,      -- clave candidata
    nombre            VARCHAR(40)  NOT NULL,
    apellido          VARCHAR(40)  NOT NULL,
    fecha_nacimiento  DATE         NOT NULL,
    CONSTRAINT piloto_codigo CHECK (codigo ~ '^[A-Z]{3}$')   -- 3 letras mayúsculas
);

-- Especialización Escudería: hereda la referencia de Competidor.
CREATE TABLE escuderia (
    ref     VARCHAR(40)  PRIMARY KEY REFERENCES competidor (ref),
    nombre  VARCHAR(60)  NOT NULL UNIQUE                     -- clave candidata
);


-- ---------------------------------------------------------------------
--  Temporada: vinculaciones y calendario
-- ---------------------------------------------------------------------

-- Relación ternaria Temporada - Piloto - Escudería.
-- Cada piloto se vincula con una sola escudería por temporada, y un dorsal
-- no se asigna a dos pilotos en la misma temporada.
CREATE TABLE vinculacion (
    temporada  INTEGER      NOT NULL REFERENCES temporada (año),
    piloto     VARCHAR(40)  NOT NULL REFERENCES piloto (ref),
    escuderia  VARCHAR(40)  NOT NULL REFERENCES escuderia (ref),
    dorsal     INTEGER      NOT NULL,
    rol        VARCHAR(8)   NOT NULL,
    PRIMARY KEY (temporada, piloto),
    CONSTRAINT vinculacion_dorsal_unico UNIQUE (temporada, dorsal),   -- clave candidata
    CONSTRAINT vinculacion_dorsal CHECK (dorsal BETWEEN 1 AND 99),
    CONSTRAINT vinculacion_rol    CHECK (rol IN ('Titular', 'Suplente'))
);

-- Gran Premio de una temporada (entidad débil de Temporada).
CREATE TABLE carrera (
    temporada     INTEGER      NOT NULL REFERENCES temporada (año),
    ronda         INTEGER      NOT NULL,
    nombre        VARCHAR(60)  NOT NULL,
    fecha         DATE         NOT NULL,
    hora          TIME         NOT NULL,
    tiene_sprint  BOOLEAN      NOT NULL DEFAULT FALSE,
    circuito      VARCHAR(40)  NOT NULL REFERENCES circuito (ref),
    PRIMARY KEY (temporada, ronda),
    CONSTRAINT carrera_fecha_unica UNIQUE (temporada, fecha),         -- clave candidata
    CONSTRAINT carrera_ronda CHECK (ronda > 0),
    CONSTRAINT carrera_año   CHECK (EXTRACT(YEAR FROM fecha) = temporada)
);


-- ---------------------------------------------------------------------
--  Gran Premio: participación (clasificación), resultados y estrategia
-- ---------------------------------------------------------------------

-- Relación participa (Carrera - Piloto) con los datos de la clasificación.
-- Es el agregado "participación" del que depende Resultado.
-- Tiempos en milisegundos; las fases no disputadas quedan vacías (NULL).
CREATE TABLE participa (
    temporada  INTEGER      NOT NULL,
    ronda      INTEGER      NOT NULL,
    piloto     VARCHAR(40)  NOT NULL REFERENCES piloto (ref),
    posicion   INTEGER,                 -- vacía si no participó en la clasificación
    q1         INTEGER,
    q2         INTEGER,
    q3         INTEGER,
    PRIMARY KEY (temporada, ronda, piloto),
    CONSTRAINT participa_posicion_unica UNIQUE (temporada, ronda, posicion),  -- clave candidata
    FOREIGN KEY (temporada, ronda) REFERENCES carrera (temporada, ronda),
    -- Restricción adicional 1: solo participan pilotos vinculados esa temporada.
    CONSTRAINT participa_vinculado FOREIGN KEY (temporada, piloto)
        REFERENCES vinculacion (temporada, piloto),
    CONSTRAINT participa_posicion CHECK (posicion > 0),
    CONSTRAINT participa_tiempos  CHECK (q1 > 0 AND q2 > 0 AND q3 > 0),
    -- Restricción adicional 5: q2 solo si hay q1, y q3 solo si hay q2.
    CONSTRAINT participa_fases CHECK ((q2 IS NULL OR q1 IS NOT NULL)
                                  AND (q3 IS NULL OR q2 IS NOT NULL))
);

-- Resultado de un piloto en la carrera principal o en la sprint
-- (entidad débil del agregado participación; clave parcial: tipo).
CREATE TABLE resultado (
    temporada      INTEGER      NOT NULL,
    ronda          INTEGER      NOT NULL,
    piloto         VARCHAR(40)  NOT NULL,
    tipo           VARCHAR(9)   NOT NULL,
    estado         INTEGER      NOT NULL REFERENCES estado (codigo),
    parrilla       INTEGER      NOT NULL,   -- 0 si salió desde el pit lane
    orden_llegada  INTEGER      NOT NULL,
    situacion      VARCHAR(14)  NOT NULL,
    posicion       INTEGER,                 -- solo si fue clasificado
    puntos         REAL         NOT NULL,
    tiempo_total   INTEGER,                 -- en ms; solo si terminó
    PRIMARY KEY (temporada, ronda, piloto, tipo),
    CONSTRAINT resultado_llegada_unica UNIQUE (temporada, ronda, tipo, orden_llegada), -- clave candidata
    FOREIGN KEY (temporada, ronda, piloto) REFERENCES participa (temporada, ronda, piloto),
    CONSTRAINT resultado_tipo      CHECK (tipo IN ('Principal', 'Sprint')),
    CONSTRAINT resultado_situacion CHECK (situacion IN ('Clasificado', 'Retirado',
                                          'Descalificado', 'No salió', 'No clasificado')),
    CONSTRAINT resultado_parrilla  CHECK (parrilla >= 0),
    CONSTRAINT resultado_llegada   CHECK (orden_llegada > 0),
    CONSTRAINT resultado_puntos    CHECK (puntos >= 0),
    CONSTRAINT resultado_tiempo    CHECK (tiempo_total > 0),
    -- Restricción adicional 6: hay posición si y solo si fue clasificado.
    CONSTRAINT resultado_posicion  CHECK ((situacion = 'Clasificado') = (posicion IS NOT NULL)
                                          AND (posicion IS NULL OR posicion > 0))
);

-- Vuelta de un piloto en la carrera principal (entidad débil de Resultado).
CREATE TABLE vuelta (
    temporada        INTEGER      NOT NULL,
    ronda            INTEGER      NOT NULL,
    piloto           VARCHAR(40)  NOT NULL,
    tipo             VARCHAR(9)   NOT NULL DEFAULT 'Principal',
    numero           INTEGER      NOT NULL,
    posicion_piloto  INTEGER      NOT NULL,
    tiempo           INTEGER      NOT NULL,   -- en ms
    PRIMARY KEY (temporada, ronda, piloto, tipo, numero),
    FOREIGN KEY (temporada, ronda, piloto, tipo)
        REFERENCES resultado (temporada, ronda, piloto, tipo),
    -- Restricción adicional 3: solo en resultados de la carrera principal.
    CONSTRAINT vuelta_principal CHECK (tipo = 'Principal'),
    CONSTRAINT vuelta_numero    CHECK (numero > 0),
    CONSTRAINT vuelta_posicion  CHECK (posicion_piloto > 0),
    CONSTRAINT vuelta_tiempo    CHECK (tiempo > 0)
);

-- Parada en boxes en la carrera principal (entidad débil de Resultado).
CREATE TABLE parada (
    temporada  INTEGER      NOT NULL,
    ronda      INTEGER      NOT NULL,
    piloto     VARCHAR(40)  NOT NULL,
    tipo       VARCHAR(9)   NOT NULL DEFAULT 'Principal',
    numero     INTEGER      NOT NULL,     -- 1, 2, 3... dentro de la carrera del piloto
    vuelta     INTEGER      NOT NULL,
    hora       TIME         NOT NULL,     -- hora del día
    duracion   INTEGER      NOT NULL,     -- tiempo en el pit lane, en ms
    PRIMARY KEY (temporada, ronda, piloto, tipo, numero),
    FOREIGN KEY (temporada, ronda, piloto, tipo)
        REFERENCES resultado (temporada, ronda, piloto, tipo),
    -- Restricción adicional 3: solo en resultados de la carrera principal.
    CONSTRAINT parada_principal CHECK (tipo = 'Principal'),
    CONSTRAINT parada_numero    CHECK (numero > 0),
    CONSTRAINT parada_vuelta    CHECK (vuelta > 0),
    CONSTRAINT parada_duracion  CHECK (duracion > 0)
);

-- ---------------------------------------------------------------------
--  Restricciones adicionales que afectan a varias tablas y no se pueden
--  expresar con CHECK; se comprueban dentro de las transacciones:
--    2. Solo hay resultados "Sprint" en carreras con tiene_sprint = TRUE (T4).
--    4. La vuelta de una parada no supera la última vuelta registrada (T5).
--    7. Una carrera solo se modifica o elimina si no tiene resultados (T1).
--  La generalización disjunta (un competidor no puede ser a la vez piloto
--  y escudería) se respeta al dar de alta los competidores (T2).
-- ---------------------------------------------------------------------
