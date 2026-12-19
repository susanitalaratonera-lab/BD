-- =====================================================================
--  BASES DE DATOS - PROYECTO FÓRMULA 1 (temporadas 2020-2024)
--  Jordi, Xabier y Sergio · 2º GrIA · Curso 2026/27
--
--  Transacciones (T1-T5) y consultas (C1-C8) sobre el esquema creado
--  con crear_tablas.sql y los datos de la carpeta CSV.
--
--  Cómo funcionan las transacciones:
--   · Cada una va entre BEGIN y COMMIT: o se guardan todos sus cambios o
--     ninguno.
--   · Usan valores de ejemplo encadenados: T1 crea un Gran Premio ficticio
--     (ronda 25 de 2024), T2 inscribe una escudería y un piloto nuevos, y
--     T3, T4 y T5 registran su clasificación, resultados y estrategia.
--     Por eso hay que ejecutarlas en orden y una sola vez.
--   · Las comprobaciones que afectan a varias tablas se hacen con un bloque
--     DO: si la condición no se cumple, RAISE EXCEPTION muestra un mensaje
--     de error y PostgreSQL cancela la transacción entera (el COMMIT final
--     se convierte en un ROLLBACK y no se guarda nada).
--   · Las demás reglas (claves, valores permitidos, q3 solo si hay q2...)
--     ya las comprueba el propio esquema.
-- =====================================================================


-- =====================================================================
--  T1 – Gestión del calendario de la temporada
-- =====================================================================

-- T1.1 Alta de la temporada, del circuito (si no existe) y de las carreras.
BEGIN;

-- La temporada 2024 ya existe; si no, se crea.
INSERT INTO temporada (año)
SELECT 2024
WHERE NOT EXISTS (SELECT 1 FROM temporada WHERE año = 2024);

-- El administrador busca el circuito por su nombre o localidad.
SELECT ref, nombre, localidad, pais
FROM circuito
WHERE nombre ILIKE '%Galicia%' OR localidad ILIKE '%Santiago%';

-- No existe, así que lo crea (el país se elige del listado ya cargado).
INSERT INTO circuito (ref, nombre, localidad, latitud, longitud, altitud, pais)
SELECT 'galicia', 'Circuito de Galicia', 'Santiago de Compostela', 42.88, -8.54, 260, 'ESP'
WHERE NOT EXISTS (SELECT 1 FROM circuito WHERE ref = 'galicia');

-- Registra dos Grandes Premios: la ronda 25, con sprint, y la ronda 26.
-- (Dos carreras de la misma temporada no pueden tener la misma fecha:
--  lo impide la clave candidata (temporada, fecha).)
INSERT INTO carrera (temporada, ronda, nombre, fecha, hora, tiene_sprint, circuito)
VALUES (2024, 25, 'Gran Premio de Galicia', '2024-12-15', '15:00', TRUE,  'galicia'),
       (2024, 26, 'Gran Premio de Compostela', '2024-12-22', '14:00', FALSE, 'galicia');

COMMIT;


-- T1.2 Cambio de fecha y hora de una carrera (solo si no tiene resultados).
BEGIN;

DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM resultado WHERE temporada = 2024 AND ronda = 25) THEN
        RAISE EXCEPTION 'La carrera 2024-25 ya tiene resultados: no se puede modificar';
    END IF;
END $$;

UPDATE carrera
SET fecha = '2024-12-14', hora = '16:00'
WHERE temporada = 2024 AND ronda = 25;

COMMIT;


-- T1.3 Eliminación de una carrera (solo si no tiene resultados).
--      Se cancela el Gran Premio de la ronda 26.
BEGIN;

DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM resultado WHERE temporada = 2024 AND ronda = 26) THEN
        RAISE EXCEPTION 'La carrera 2024-26 ya tiene resultados: no se puede eliminar';
    END IF;
END $$;

-- Si tuviera participaciones registradas (clasificación), se borran antes.
DELETE FROM participa WHERE temporada = 2024 AND ronda = 26;
DELETE FROM carrera   WHERE temporada = 2024 AND ronda = 26;

COMMIT;

-- Prueba de error (descomentar para comprobarla): la ronda 1 de 2024 ya
-- tiene resultados, así que T1.2 o T1.3 sobre ella se cancelan.
--   BEGIN;
--   DO $$ BEGIN IF EXISTS (SELECT 1 FROM resultado WHERE temporada = 2024 AND ronda = 1)
--         THEN RAISE EXCEPTION 'La carrera 2024-1 ya tiene resultados: no se puede eliminar';
--         END IF; END $$;
--   DELETE FROM carrera WHERE temporada = 2024 AND ronda = 1;
--   COMMIT;


-- =====================================================================
--  T2 – Inscripción de escuderías y pilotos en la temporada
-- =====================================================================

-- T2.1 Alta de una escudería y de un piloto, y vinculación entre ellos.
BEGIN;

-- Busca la escudería por su nombre: no existe.
SELECT ref, nombre FROM escuderia WHERE nombre ILIKE '%Galicia%';

-- Generalización disjunta: la referencia no puede pertenecer ya a un piloto.
DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM piloto WHERE ref = 'galicia_racing') THEN
        RAISE EXCEPTION 'La referencia galicia_racing ya es un piloto';
    END IF;
END $$;

-- Se crea primero como competidor (referencia y nacionalidad) y después
-- como escudería (nombre, que no se puede repetir).
INSERT INTO competidor (ref, nacionalidad) VALUES ('galicia_racing', 'ESP');
INSERT INTO escuderia  (ref, nombre)       VALUES ('galicia_racing', 'Galicia Racing');

-- Busca el piloto por nombre, apellido o código: solo aparece Carlos Sainz,
-- así que Carlos Otero no existe todavía.
SELECT ref, codigo, nombre, apellido
FROM piloto
WHERE nombre ILIKE 'Carlos' OR apellido ILIKE 'Otero' OR codigo = 'OTE';

DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM escuderia WHERE ref = 'otero') THEN
        RAISE EXCEPTION 'La referencia otero ya es una escudería';
    END IF;
END $$;

INSERT INTO competidor (ref, nacionalidad) VALUES ('otero', 'ESP');
INSERT INTO piloto (ref, codigo, nombre, apellido, fecha_nacimiento)
VALUES ('otero', 'OTE', 'Carlos', 'Otero', '2003-05-14');

-- Vinculación para 2024: cada piloto, una sola escudería por temporada
-- (clave primaria) y dorsal libre en la temporada (clave candidata).
DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM vinculacion WHERE temporada = 2024 AND dorsal = 9) THEN
        RAISE EXCEPTION 'El dorsal 9 ya está asignado en 2024';
    END IF;
END $$;

INSERT INTO vinculacion (temporada, piloto, escuderia, dorsal, rol)
VALUES (2024, 'otero', 'galicia_racing', 9, 'Titular');

COMMIT;


-- T2.2 Corrección de los datos de un piloto (todo salvo la referencia).
BEGIN;

UPDATE piloto
SET fecha_nacimiento = '2003-05-04'
WHERE ref = 'otero';

COMMIT;


-- =====================================================================
--  T3 – Registro de la sesión de clasificación
-- =====================================================================
--  Cada piloto vinculado esa temporada registra su posición y su mejor
--  vuelta (ms) en cada fase que disputó: Q1 todos, Q2 los 15 mejores de
--  Q1 y Q3 los 10 mejores de Q2. Las fases no disputadas quedan a NULL.
--  El esquema impide registrar a un piloto no vinculado (clave foránea a
--  vinculacion), repetir piloto o posición, y tener Q3 sin Q2 o Q2 sin Q1.
BEGIN;

-- Selecciona la carrera.
SELECT temporada, ronda, nombre, fecha FROM carrera WHERE temporada = 2024 AND ronda = 25;

DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM participa WHERE temporada = 2024 AND ronda = 25) THEN
        RAISE EXCEPTION 'La clasificación de la carrera 2024-25 ya está registrada';
    END IF;
END $$;

INSERT INTO participa (temporada, ronda, piloto, posicion, q1, q2, q3)
VALUES (2024, 25, 'max_verstappen', 1, 81250, 80790, 80412),
       (2024, 25, 'norris',         2, 81410, 80955, 80530),
       (2024, 25, 'otero',          3, 81980, 81620, NULL);   -- eliminado en Q2

COMMIT;


-- =====================================================================
--  T4 – Registro de los resultados de la carrera y de la sprint
-- =====================================================================

-- T4.1 Resultados de la sprint.
BEGIN;

DO $$
BEGIN
    -- Solo se registra la sprint si la carrera la incluye (T1).
    IF NOT EXISTS (SELECT 1 FROM carrera
                   WHERE temporada = 2024 AND ronda = 25 AND tiene_sprint) THEN
        RAISE EXCEPTION 'La carrera 2024-25 no tiene sprint';
    END IF;
    -- No puede haber ya resultados de este tipo.
    IF EXISTS (SELECT 1 FROM resultado
               WHERE temporada = 2024 AND ronda = 25 AND tipo = 'Sprint') THEN
        RAISE EXCEPTION 'Ya hay resultados de la sprint de la carrera 2024-25';
    END IF;
END $$;

INSERT INTO resultado (temporada, ronda, piloto, tipo, estado, parrilla, orden_llegada,
                       situacion, posicion, puntos, tiempo_total)
VALUES (2024, 25, 'norris',         'Sprint', 1, 2, 1, 'Clasificado', 1, 8, 1830512),
       (2024, 25, 'max_verstappen', 'Sprint', 1, 1, 2, 'Clasificado', 2, 7, 1831904),
       (2024, 25, 'otero',          'Sprint', 1, 3, 3, 'Clasificado', 3, 6, 1838270);

COMMIT;


-- T4.2 Resultados de la carrera principal.
--      Situación y posición: Otero abandona por una avería de motor
--      (estado 5, «Engine»), así que su situación es «Retirado», su
--      posición queda vacía y no tiene tiempo total.
BEGIN;

DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM resultado
               WHERE temporada = 2024 AND ronda = 25 AND tipo = 'Principal') THEN
        RAISE EXCEPTION 'Ya hay resultados de la carrera principal 2024-25';
    END IF;
END $$;

INSERT INTO resultado (temporada, ronda, piloto, tipo, estado, parrilla, orden_llegada,
                       situacion, posicion, puntos, tiempo_total)
VALUES (2024, 25, 'max_verstappen', 'Principal', 1, 1, 1, 'Clasificado', 1, 25, 5521307),
       (2024, 25, 'norris',         'Principal', 1, 2, 2, 'Clasificado', 2, 18, 5524119),
       (2024, 25, 'otero',          'Principal', 5, 3, 3, 'Retirado',  NULL, 0, NULL);

-- Comprobación de lo registrado, con la descripción del estado.
SELECT r.tipo, r.orden_llegada, r.piloto, r.situacion, r.posicion, r.puntos, e.descripcion
FROM resultado r JOIN estado e ON e.codigo = r.estado
WHERE r.temporada = 2024 AND r.ronda = 25
ORDER BY r.tipo, r.orden_llegada;

COMMIT;

-- Prueba de error (descomentar para comprobarla): la carrera 2024-24 no
-- tiene sprint, así que T4.1 sobre ella se cancela.
--   BEGIN;
--   DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM carrera WHERE temporada = 2024
--         AND ronda = 24 AND tiene_sprint)
--         THEN RAISE EXCEPTION 'La carrera 2024-24 no tiene sprint'; END IF; END $$;
--   COMMIT;


-- =====================================================================
--  T5 – Registro de la estrategia en pista
-- =====================================================================

-- T5.1 Importación de los tiempos por vuelta de la carrera principal.
--      (Ejemplo abreviado: tres vueltas; Otero abandona en la segunda.)
BEGIN;

INSERT INTO vuelta (temporada, ronda, piloto, tipo, numero, posicion_piloto, tiempo)
VALUES (2024, 25, 'max_verstappen', 'Principal', 1, 1, 86120),
       (2024, 25, 'max_verstappen', 'Principal', 2, 1, 84305),
       (2024, 25, 'max_verstappen', 'Principal', 3, 1, 84011),
       (2024, 25, 'norris',         'Principal', 1, 2, 86544),
       (2024, 25, 'norris',         'Principal', 2, 2, 84290),
       (2024, 25, 'norris',         'Principal', 3, 2, 84187),
       (2024, 25, 'otero',          'Principal', 1, 3, 87002),
       (2024, 25, 'otero',          'Principal', 2, 3, 85911);

COMMIT;


-- T5.2 Registro de una parada en boxes.
--      El número de parada lo genera el sistema (siguiente al último del
--      piloto en esa carrera) y la vuelta no puede superar la última vuelta
--      registrada del piloto.
BEGIN;

DO $$
BEGIN
    IF 2 > (SELECT COALESCE(MAX(numero), 0) FROM vuelta
            WHERE temporada = 2024 AND ronda = 25 AND piloto = 'norris'
              AND tipo = 'Principal') THEN
        RAISE EXCEPTION 'La vuelta 2 supera la última vuelta registrada de norris';
    END IF;
END $$;

INSERT INTO parada (temporada, ronda, piloto, tipo, numero, vuelta, hora, duracion)
SELECT 2024, 25, 'norris', 'Principal', COALESCE(MAX(numero), 0) + 1, 2, '16:42:10', 22874
FROM parada
WHERE temporada = 2024 AND ronda = 25 AND piloto = 'norris' AND tipo = 'Principal';

COMMIT;


-- T5.3 Corrección de la vuelta y la duración de una parada.
BEGIN;

DO $$
BEGIN
    IF 3 > (SELECT COALESCE(MAX(numero), 0) FROM vuelta
            WHERE temporada = 2024 AND ronda = 25 AND piloto = 'norris'
              AND tipo = 'Principal') THEN
        RAISE EXCEPTION 'La vuelta 3 supera la última vuelta registrada de norris';
    END IF;
END $$;

UPDATE parada
SET vuelta = 3, duracion = 23105
WHERE temporada = 2024 AND ronda = 25 AND piloto = 'norris'
  AND tipo = 'Principal' AND numero = 1;

COMMIT;


-- =====================================================================
--  CONSULTAS
-- =====================================================================
--  Los datos que indica el usuario (temporada, mínimo de puntos...) están
--  en un bloque "param" al principio de cada consulta: basta con cambiar
--  ahí los valores. Los tiempos se muestran en segundos.
--  Nota: si se han ejecutado antes las transacciones, el Gran Premio de
--  ejemplo (ronda 25 de 2024) también cuenta en las consultas de 2024.
-- =====================================================================


-- ---------------------------------------------------------------------
--  C1 – Campeones de cada temporada
--  Puntos = suma de todos los resultados de la temporada (principal y
--  sprint); victorias = carreras principales ganadas. Campeón: más puntos
--  y, si hay empate, más victorias. La escudería de cada piloto es la de
--  su vinculación.
-- ---------------------------------------------------------------------
WITH pilotos AS (
    SELECT r.temporada, r.piloto,
           SUM(r.puntos) AS puntos,
           SUM(CASE WHEN r.tipo = 'Principal' AND r.posicion = 1 THEN 1 ELSE 0 END) AS victorias
    FROM resultado r
    GROUP BY r.temporada, r.piloto
),
escuderias AS (
    SELECT r.temporada, v.escuderia,
           SUM(r.puntos) AS puntos,
           SUM(CASE WHEN r.tipo = 'Principal' AND r.posicion = 1 THEN 1 ELSE 0 END) AS victorias
    FROM resultado r
    JOIN vinculacion v ON v.temporada = r.temporada AND v.piloto = r.piloto
    GROUP BY r.temporada, v.escuderia
),
campeon_piloto AS (
    SELECT p.*, RANK() OVER (PARTITION BY p.temporada
                             ORDER BY p.puntos DESC, p.victorias DESC) AS puesto
    FROM pilotos p
),
campeon_escuderia AS (
    SELECT e.*, RANK() OVER (PARTITION BY e.temporada
                             ORDER BY e.puntos DESC, e.victorias DESC) AS puesto
    FROM escuderias e
)
SELECT cp.temporada                         AS año,
       pi.nombre || ' ' || pi.apellido      AS piloto_campeon,
       ep.nombre                            AS escuderia_del_piloto,
       cp.puntos                            AS puntos_piloto,
       cp.victorias                         AS victorias_piloto,
       es.nombre                            AS escuderia_campeona,
       ce.puntos                            AS puntos_escuderia,
       ce.victorias                         AS victorias_escuderia
FROM campeon_piloto cp
JOIN piloto pi       ON pi.ref = cp.piloto
JOIN vinculacion v   ON v.temporada = cp.temporada AND v.piloto = cp.piloto
JOIN escuderia ep    ON ep.ref = v.escuderia
JOIN campeon_escuderia ce ON ce.temporada = cp.temporada AND ce.puesto = 1
JOIN escuderia es    ON es.ref = ce.escuderia
WHERE cp.puesto = 1
ORDER BY año;


-- ---------------------------------------------------------------------
--  C2 – Balance de los pilotos en una temporada
--  Podios y victorias: carreras principales. Pole: posición 1 en la
--  clasificación. Vuelta rápida: la vuelta de menor tiempo de la carrera
--  principal. Abandonos: situación «Retirado».
-- ---------------------------------------------------------------------
WITH param AS (SELECT 2023 AS temporada),
res AS (
    SELECT r.piloto,
           SUM(r.puntos) AS puntos,
           SUM(CASE WHEN r.tipo = 'Principal' AND r.posicion = 1  THEN 1 ELSE 0 END) AS victorias,
           SUM(CASE WHEN r.tipo = 'Principal' AND r.posicion <= 3 THEN 1 ELSE 0 END) AS podios,
           SUM(CASE WHEN r.tipo = 'Principal' AND r.situacion = 'Retirado' THEN 1 ELSE 0 END) AS abandonos
    FROM resultado r, param
    WHERE r.temporada = param.temporada
    GROUP BY r.piloto
),
poles AS (
    SELECT pa.piloto, COUNT(*) AS poles
    FROM participa pa, param
    WHERE pa.temporada = param.temporada AND pa.posicion = 1
    GROUP BY pa.piloto
),
vueltas_rapidas AS (
    SELECT v.piloto, COUNT(*) AS vueltas_rapidas
    FROM vuelta v, param
    WHERE v.temporada = param.temporada
      AND v.tiempo = (SELECT MIN(v2.tiempo) FROM vuelta v2
                      WHERE v2.temporada = v.temporada AND v2.ronda = v.ronda)
    GROUP BY v.piloto
)
SELECT RANK() OVER (ORDER BY COALESCE(res.puntos, 0) DESC,
                             COALESCE(res.victorias, 0) DESC) AS posicion_final,
       p.nombre || ' ' || p.apellido   AS piloto,
       COALESCE(res.puntos, 0)          AS puntos,
       COALESCE(res.victorias, 0)       AS victorias,
       COALESCE(res.podios, 0)          AS podios,
       COALESCE(poles.poles, 0)         AS poles,
       COALESCE(vr.vueltas_rapidas, 0)  AS vueltas_rapidas,
       COALESCE(res.abandonos, 0)       AS abandonos
FROM vinculacion vi
JOIN param            ON vi.temporada = param.temporada
JOIN piloto p         ON p.ref = vi.piloto
LEFT JOIN res         ON res.piloto = vi.piloto
LEFT JOIN poles       ON poles.piloto = vi.piloto
LEFT JOIN vueltas_rapidas vr ON vr.piloto = vi.piloto
ORDER BY posicion_final, piloto;


-- ---------------------------------------------------------------------
--  C3 – Temporadas destacadas de los pilotos   (GROUP BY + HAVING)
-- ---------------------------------------------------------------------
SELECT p.nombre, p.apellido,
       pa.gentilicio  AS nacionalidad,
       r.temporada    AS año,
       SUM(r.puntos)  AS total_puntos
FROM resultado r
JOIN piloto p      ON p.ref = r.piloto
JOIN competidor c  ON c.ref = p.ref
JOIN pais pa       ON pa.codigo = c.nacionalidad
GROUP BY p.ref, p.nombre, p.apellido, pa.gentilicio, r.temporada
HAVING SUM(r.puntos) > 100                    -- mínimo de puntos indicado
ORDER BY total_puntos DESC;


-- ---------------------------------------------------------------------
--  C4 – Evolución del campeonato ronda a ronda
--  Puntos acumulados (principal + sprint) hasta cada ronda y posición en
--  el campeonato en ese momento. Se calculan para todos los pilotos (o
--  escuderías) y al final se muestran solo los indicados.
-- ---------------------------------------------------------------------

-- C4 (a) Pilotos
WITH param AS (SELECT 2024 AS temporada),
puntos_ronda AS (
    SELECT c.ronda, c.nombre AS gran_premio, vi.piloto,
           COALESCE(SUM(r.puntos), 0) AS puntos
    FROM carrera c
    JOIN param          ON c.temporada = param.temporada
    JOIN vinculacion vi ON vi.temporada = c.temporada
    LEFT JOIN resultado r ON r.temporada = c.temporada AND r.ronda = c.ronda
                         AND r.piloto = vi.piloto
    WHERE EXISTS (SELECT 1 FROM resultado x                 -- solo rondas ya disputadas
                  WHERE x.temporada = c.temporada AND x.ronda = c.ronda)
    GROUP BY c.ronda, c.nombre, vi.piloto
),
acumulado AS (
    SELECT pr.*, SUM(pr.puntos) OVER (PARTITION BY pr.piloto ORDER BY pr.ronda) AS acumulados
    FROM puntos_ronda pr
),
clasificacion AS (
    SELECT a.*, RANK() OVER (PARTITION BY a.ronda ORDER BY a.acumulados DESC) AS posicion
    FROM acumulado a
)
SELECT cl.ronda, cl.gran_premio, p.nombre || ' ' || p.apellido AS piloto,
       cl.acumulados AS puntos_acumulados, cl.posicion
FROM clasificacion cl
JOIN piloto p ON p.ref = cl.piloto
WHERE cl.piloto IN ('max_verstappen', 'norris')            -- pilotos indicados
ORDER BY cl.ronda, cl.posicion;

-- C4 (b) Escuderías
WITH param AS (SELECT 2024 AS temporada),
puntos_ronda AS (
    SELECT c.ronda, c.nombre AS gran_premio, e.ref AS escuderia,
           COALESCE(SUM(r.puntos), 0) AS puntos
    FROM carrera c
    JOIN param ON c.temporada = param.temporada
    JOIN escuderia e ON EXISTS (SELECT 1 FROM vinculacion v
                                WHERE v.temporada = c.temporada AND v.escuderia = e.ref)
    LEFT JOIN vinculacion vi ON vi.temporada = c.temporada AND vi.escuderia = e.ref
    LEFT JOIN resultado r    ON r.temporada = c.temporada AND r.ronda = c.ronda
                            AND r.piloto = vi.piloto
    WHERE EXISTS (SELECT 1 FROM resultado x
                  WHERE x.temporada = c.temporada AND x.ronda = c.ronda)
    GROUP BY c.ronda, c.nombre, e.ref
),
acumulado AS (
    SELECT pr.*, SUM(pr.puntos) OVER (PARTITION BY pr.escuderia ORDER BY pr.ronda) AS acumulados
    FROM puntos_ronda pr
),
clasificacion AS (
    SELECT a.*, RANK() OVER (PARTITION BY a.ronda ORDER BY a.acumulados DESC) AS posicion
    FROM acumulado a
)
SELECT cl.ronda, cl.gran_premio, e.nombre AS escuderia,
       cl.acumulados AS puntos_acumulados, cl.posicion
FROM clasificacion cl
JOIN escuderia e ON e.ref = cl.escuderia
WHERE cl.escuderia IN ('mclaren', 'ferrari', 'red_bull')   -- escuderías indicadas
ORDER BY cl.ronda, cl.posicion;


-- ---------------------------------------------------------------------
--  C5 – Remontadas
--  Posiciones ganadas = posición de salida - posición final, en las
--  carreras principales en que fue clasificado. Se excluyen las salidas
--  desde el pit lane (parrilla 0), que no tienen posición de salida.
-- ---------------------------------------------------------------------
WITH param AS (SELECT 2023 AS temporada),
ganadas AS (
    SELECT r.piloto, r.ronda, r.parrilla - r.posicion AS posiciones_ganadas
    FROM resultado r, param
    WHERE r.temporada = param.temporada AND r.tipo = 'Principal'
      AND r.situacion = 'Clasificado' AND r.parrilla > 0
),
mejor AS (
    SELECT g.*, ROW_NUMBER() OVER (PARTITION BY g.piloto
                                   ORDER BY g.posiciones_ganadas DESC, g.ronda) AS orden
    FROM ganadas g
)
SELECT p.nombre || ' ' || p.apellido        AS piloto,
       COUNT(*)                              AS carreras_clasificado,
       ROUND(AVG(g.posiciones_ganadas), 2)   AS media_posiciones_ganadas,
       m.posiciones_ganadas                  AS mayor_remontada,
       c.nombre                              AS gran_premio_mayor_remontada
FROM ganadas g
JOIN piloto p  ON p.ref = g.piloto
JOIN mejor m   ON m.piloto = g.piloto AND m.orden = 1
JOIN carrera c ON c.temporada = (SELECT temporada FROM param) AND c.ronda = m.ronda
GROUP BY p.ref, p.nombre, p.apellido, m.posiciones_ganadas, c.nombre
ORDER BY media_posiciones_ganadas DESC;


-- ---------------------------------------------------------------------
--  C6 – Paradas en boxes por escudería
--  Circuito opcional: NULL = todos. Se excluyen las paradas de más de
--  60 s, que corresponden a interrupciones con bandera roja y no a
--  paradas reales.
-- ---------------------------------------------------------------------
WITH param AS (SELECT 2023 AS temporada, CAST(NULL AS VARCHAR) AS circuito),  -- p. ej. 'monza'
paradas AS (
    SELECT vi.escuderia, pa.piloto, c.nombre AS gran_premio, pa.duracion
    FROM parada pa
    JOIN param          ON pa.temporada = param.temporada
    JOIN carrera c      ON c.temporada = pa.temporada AND c.ronda = pa.ronda
    JOIN vinculacion vi ON vi.temporada = pa.temporada AND vi.piloto = pa.piloto
    WHERE (param.circuito IS NULL OR c.circuito = param.circuito)
      AND pa.duracion <= 60000
),
mas_rapida AS (
    SELECT p.*, ROW_NUMBER() OVER (PARTITION BY p.escuderia ORDER BY p.duracion) AS orden
    FROM paradas p
)
SELECT e.nombre                               AS escuderia,
       COUNT(*)                               AS paradas,
       ROUND(AVG(p.duracion) / 1000.0, 3)     AS duracion_media_s,
       ROUND(MIN(p.duracion) / 1000.0, 3)     AS duracion_minima_s,
       mr.gran_premio                         AS gran_premio_mas_rapida,
       pi.nombre || ' ' || pi.apellido        AS piloto_mas_rapida
FROM paradas p
JOIN escuderia e   ON e.ref = p.escuderia
JOIN mas_rapida mr ON mr.escuderia = p.escuderia AND mr.orden = 1
JOIN piloto pi     ON pi.ref = mr.piloto
GROUP BY e.nombre, mr.gran_premio, pi.nombre, pi.apellido
ORDER BY duracion_media_s;


-- ---------------------------------------------------------------------
--  C7 – Fiabilidad de las escuderías
--  Participaciones: resultados en carreras principales. Abandonos:
--  situación «Retirado». Causa más frecuente: estado que más se repite
--  entre sus abandonos (vacía si no tuvo ninguno).
-- ---------------------------------------------------------------------
WITH param AS (SELECT temporada FROM (VALUES (2022), (2023)) AS t(temporada)),  -- temporadas indicadas
datos AS (
    SELECT vi.escuderia, r.situacion, r.estado
    FROM resultado r
    JOIN vinculacion vi ON vi.temporada = r.temporada AND vi.piloto = r.piloto
    WHERE r.tipo = 'Principal' AND r.temporada IN (SELECT temporada FROM param)
),
causas AS (
    SELECT d.escuderia, d.estado, COUNT(*) AS veces,
           ROW_NUMBER() OVER (PARTITION BY d.escuderia ORDER BY COUNT(*) DESC, d.estado) AS orden
    FROM datos d
    WHERE d.situacion = 'Retirado'
    GROUP BY d.escuderia, d.estado
)
SELECT e.nombre AS escuderia,
       COUNT(*) AS participaciones,
       SUM(CASE WHEN d.situacion = 'Retirado' THEN 1 ELSE 0 END) AS abandonos,
       ROUND(100.0 * SUM(CASE WHEN d.situacion = 'Retirado' THEN 1 ELSE 0 END) / COUNT(*), 2)
                AS porcentaje_abandonos,
       es.descripcion AS causa_mas_frecuente
FROM datos d
JOIN escuderia e       ON e.ref = d.escuderia
LEFT JOIN causas ca    ON ca.escuderia = d.escuderia AND ca.orden = 1
LEFT JOIN estado es    ON es.codigo = ca.estado
GROUP BY e.nombre, es.descripcion
ORDER BY porcentaje_abandonos DESC;


-- ---------------------------------------------------------------------
--  C8 – Circuitos usados en una temporada   (JOIN externo)
--  Todos los circuitos aparecen; si no se corrió en ellos esa temporada,
--  los datos de la carrera quedan vacíos y salen al final.
-- ---------------------------------------------------------------------
SELECT ci.nombre AS circuito, ci.localidad, pa.nombre AS pais,
       c.ronda, c.nombre AS gran_premio, c.fecha,
       p.nombre || ' ' || p.apellido AS ganador
FROM circuito ci
JOIN pais pa ON pa.codigo = ci.pais
LEFT JOIN carrera c   ON c.circuito = ci.ref AND c.temporada = 2021   -- temporada indicada
LEFT JOIN resultado r ON r.temporada = c.temporada AND r.ronda = c.ronda
                     AND r.tipo = 'Principal' AND r.posicion = 1
LEFT JOIN piloto p    ON p.ref = r.piloto
ORDER BY c.fecha NULLS LAST, ci.nombre;
