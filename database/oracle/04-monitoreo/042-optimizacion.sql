-- 042: copias con volumen PERF_* (100k reservaciones y 100k bloques), planes ANTES, mejoras y planes DESPUES de 2 consultas reales.
-- Lo ejecuta CITARI. Orden: despues de api-dev/*; la medicion real (lecturas logicas/tiempo) la hace 043-medicion-admin.sql como ADMIN.
-- Solo crea objetos PERF_*; no toca las 24 tablas reales ni crea indices sobre ellas. Re-ejecutable (reconstruye las copias).
SET PAGESIZE 200
SET LINESIZE 220
SET FEEDBACK ON
SET SERVEROUTPUT ON
SET SQLBLANKLINES ON
WHENEVER SQLERROR EXIT FAILURE

PROMPT === 0. Limpieza de ejecuciones previas (solo objetos PERF_*)
BEGIN
  FOR o IN (SELECT 'DROP VIEW ' || view_name AS ddl FROM user_views WHERE view_name LIKE 'PERF\_%' ESCAPE '\') LOOP
    EXECUTE IMMEDIATE o.ddl;
  END LOOP;
  FOR o IN (SELECT 'DROP TABLE ' || table_name || ' PURGE' AS ddl FROM user_tables WHERE table_name LIKE 'PERF\_%' ESCAPE '\') LOOP
    EXECUTE IMMEDIATE o.ddl;
  END LOOP;
END;
/

PROMPT === 1. Copias con volumen, generadas con CONNECT BY a partir de dominios, localidades, clientes, servicios reales
-- 100.000 bloques repartidos entre las 50 localidades reales; la mitad de las fechas ya paso, la otra mitad es futura.
CREATE TABLE perf_bloques AS
WITH n  AS (SELECT LEVEL AS n FROM dual CONNECT BY LEVEL <= 100000),
     lc AS (SELECT localidad_id, dominio_id, ROW_NUMBER() OVER (ORDER BY localidad_id) - 1 AS rn,
                   COUNT(*) OVER () AS cnt FROM localidades)
SELECT n.n                                              AS bloque_id,
       lc.dominio_id, lc.localidad_id,
       TRUNC(SYSDATE) + MOD(n.n, 400) - 200             AS fecha_de_bloque,
       CAST(TRUNC(SYSDATE) + MOD(n.n, 400) - 200 + (8 + MOD(n.n, 10)) / 24 AS TIMESTAMP)       AS fecha_inicio,
       CAST(TRUNC(SYSDATE) + MOD(n.n, 400) - 200 + (9 + MOD(n.n, 10)) / 24 AS TIMESTAMP)       AS fecha_final,
       CASE WHEN MOD(n.n, 10) = 0 THEN 0 ELSE 1 END     AS activo,
       SYSTIMESTAMP                                     AS creado_en
FROM   n JOIN lc ON lc.rn = MOD(n.n, lc.cnt);

-- 100.000 reservaciones: 60.000 ocupan un bloque (relacion 1:1 por indice unico, como la real); 40.000 sin bloque.
CREATE TABLE perf_reservaciones AS
WITH n  AS (SELECT LEVEL AS n FROM dual CONNECT BY LEVEL <= 100000),
     cl AS (SELECT cliente_id, ROW_NUMBER() OVER (ORDER BY cliente_id) - 1 AS rn, COUNT(*) OVER () AS cnt FROM clientes),
     sv AS (SELECT servicio_id, ROW_NUMBER() OVER (ORDER BY servicio_id) - 1 AS rn, COUNT(*) OVER () AS cnt FROM servicios)
SELECT n.n                                   AS reserva_id,
       b.dominio_id, cl.cliente_id, sv.servicio_id, b.localidad_id,
       CASE WHEN n.n <= 60000 THEN n.n END   AS bloque_disponibilidad_id,
       MOD(n.n, 5) + 1                       AS estado_reservacion_id,      -- 1..5: pendiente, confirmada, cancelada, completada, reagendada
       b.fecha_inicio, b.fecha_final,
       'nota cliente ' || n.n                AS nota_cliente,
       SYSTIMESTAMP                          AS creado_en
FROM   n
JOIN   perf_bloques b ON b.bloque_id = CASE WHEN n.n <= 60000 THEN n.n ELSE n.n - 60000 END
JOIN   cl ON cl.rn = MOD(n.n, cl.cnt)
JOIN   sv ON sv.rn = MOD(n.n, sv.cnt);

ALTER TABLE perf_bloques        ADD CONSTRAINT pk_perf_bloques PRIMARY KEY (bloque_id);
ALTER TABLE perf_reservaciones  ADD CONSTRAINT pk_perf_reservaciones PRIMARY KEY (reserva_id);

PROMPT === 1b. Indices base: los mismos que tienen las tablas reales (PK y FK), para no medir contra una copia sin indices
CREATE INDEX ix_perf_bloques_dominio_id        ON perf_bloques (dominio_id);
CREATE INDEX ix_perf_bloques_localidad_id      ON perf_bloques (localidad_id);
CREATE INDEX ix_perf_reserv_dominio_id         ON perf_reservaciones (dominio_id);
CREATE INDEX ix_perf_reserv_cliente_id         ON perf_reservaciones (cliente_id);
CREATE INDEX ix_perf_reserv_servicio_id        ON perf_reservaciones (servicio_id);
CREATE INDEX ix_perf_reserv_localidad_id       ON perf_reservaciones (localidad_id);
CREATE INDEX ix_perf_reserv_estado_id          ON perf_reservaciones (estado_reservacion_id);
CREATE UNIQUE INDEX ux_perf_reserv_bloque      ON perf_reservaciones (bloque_disponibilidad_id);

BEGIN
  DBMS_STATS.GATHER_TABLE_STATS(USER, 'PERF_BLOQUES',       cascade => TRUE);
  DBMS_STATS.GATHER_TABLE_STATS(USER, 'PERF_RESERVACIONES', cascade => TRUE);
END;
/

PROMPT === 1c. Vistas PERF_ identicas a las reales, apuntando a las copias (se omiten codigo_rastreo y nota_interna: el LEFT JOIN a codigos_de_rastreos no cambia el acceso a reservaciones)
CREATE OR REPLACE VIEW perf_v_estado_disponibilidad AS
SELECT b.bloque_id, b.dominio_id, d.slug AS dominio_slug, b.localidad_id, l.nombre AS localidad_nombre,
       b.fecha_de_bloque, b.fecha_inicio, b.fecha_final, b.activo AS bloque_activo,
       CASE WHEN r.reserva_id IS NOT NULL THEN 1 ELSE 0 END AS reservado, r.reserva_id
FROM   perf_bloques b
JOIN   localidades l ON l.localidad_id = b.localidad_id
JOIN   dominios d    ON d.dominio_id   = b.dominio_id
LEFT JOIN (SELECT r0.reserva_id, r0.bloque_disponibilidad_id
           FROM   perf_reservaciones r0
           JOIN   estados_reservaciones er2 ON er2.estado_reservacion_id = r0.estado_reservacion_id
           WHERE  er2.nombre <> 'cancelada') r ON r.bloque_disponibilidad_id = b.bloque_id;

CREATE OR REPLACE VIEW perf_v_detalle_reservaciones AS
SELECT r.reserva_id, r.dominio_id, d.nombre AS dominio_nombre, d.slug AS dominio_slug, c.cliente_id,
       TRIM(c.nombre || ' ' || c.apellido_1 || NVL2(c.apellido_2, ' ' || c.apellido_2, '')) AS cliente_nombre,
       cco.correo AS cliente_correo, s.servicio_id, s.nombre AS servicio_nombre, s.duracion_minutos,
       l.localidad_id, l.nombre AS localidad_nombre, er.nombre AS estado,
       r.fecha_inicio, r.fecha_final, r.nota_cliente, r.creado_en
FROM   perf_reservaciones r
JOIN   dominios d ON d.dominio_id = r.dominio_id
JOIN   clientes c ON c.cliente_id = r.cliente_id
JOIN   servicios s ON s.servicio_id = r.servicio_id
JOIN   localidades l ON l.localidad_id = r.localidad_id
JOIN   estados_reservaciones er ON er.estado_reservacion_id = r.estado_reservacion_id
OUTER APPLY (SELECT cc.correo FROM clientes_correos cc WHERE cc.cliente_id = c.cliente_id
             ORDER BY cc.cliente_correo_id FETCH FIRST 1 ROWS ONLY) cco;

PROMPT === 1d. Volumen y distribucion de las copias
SELECT 'PERF_BLOQUES' AS tabla, COUNT(*) AS filas, COUNT(DISTINCT dominio_id) AS dominios FROM perf_bloques
UNION ALL
SELECT 'PERF_RESERVACIONES', COUNT(*), COUNT(DISTINCT dominio_id) FROM perf_reservaciones;
SELECT estado_reservacion_id AS estado, COUNT(*) AS filas FROM perf_reservaciones GROUP BY estado_reservacion_id ORDER BY 1;

PROMPT === 2. Indices existentes (reales) de las tablas de origen, para no duplicar
SELECT index_name, LISTAGG(column_name, ', ') WITHIN GROUP (ORDER BY column_position) AS columnas
FROM   user_ind_columns
WHERE  table_name IN ('RESERVACIONES', 'BLOQUES_DE_DISPONIBILIDAD')
GROUP  BY index_name ORDER BY index_name;

VARIABLE slug VARCHAR2(100)
VARIABLE dom  NUMBER
BEGIN
  :dom := 7;
  SELECT slug INTO :slug FROM dominios WHERE dominio_id = :dom;
END;
/

PROMPT ====================================================================
PROMPT CONSULTA 1 (availability_repository, GET /public/{slug}/availability): bloques libres futuros de un dominio
PROMPT ====================================================================
PROMPT --- 3. ANTES (EXPLAIN PLAN)
EXPLAIN PLAN SET STATEMENT_ID = 'Q1_ANTES' FOR
SELECT /*+ NO_RESULT_CACHE */ bloque_id, fecha_de_bloque, fecha_inicio, fecha_final, reservado, localidad_id, localidad_nombre
FROM   perf_v_estado_disponibilidad
WHERE  dominio_slug = :slug AND bloque_activo = 1 AND reservado = 0 AND fecha_inicio > CAST(SYSDATE AS TIMESTAMP)
ORDER  BY fecha_de_bloque, fecha_inicio;
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY('PLAN_TABLE', 'Q1_ANTES', 'TYPICAL'));

PROMPT ====================================================================
PROMPT CONSULTA 2 (booking_repository.list_by_tenant, GET /bookings): pagina 1 de reservaciones confirmadas de un dominio
PROMPT ====================================================================
PROMPT --- 4. ANTES (EXPLAIN PLAN)
EXPLAIN PLAN SET STATEMENT_ID = 'Q2_ANTES' FOR
SELECT /*+ NO_RESULT_CACHE */ v.reserva_id, v.dominio_id, v.localidad_id, v.servicio_id, v.localidad_nombre, v.cliente_nombre,
       v.servicio_nombre, v.fecha_inicio, v.fecha_final, v.estado, v.nota_cliente, v.creado_en
FROM   perf_v_detalle_reservaciones v
WHERE  v.dominio_id = :dom AND v.estado = 'confirmada'
ORDER  BY v.fecha_inicio DESC, v.reserva_id DESC
OFFSET 0 ROWS FETCH NEXT 20 ROWS ONLY;
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY('PLAN_TABLE', 'Q2_ANTES', 'TYPICAL'));

PROMPT === 5. MEJORAS (solo sobre las copias PERF_)
-- Q1 (hipotesis): el filtro por dominio + activo y el ORDER BY fecha_de_bloque, fecha_inicio se podrian resolver con un solo
--     indice. No existe uno equivalente (ver paso 2). 043 mide si el optimizador lo usa y si mejora; el resultado esta en la evidencia.
CREATE INDEX ix_perf_bloques_dom_act_fecha ON perf_bloques (dominio_id, activo, fecha_de_bloque, fecha_inicio);
-- Q2: el indice (dominio_id, fecha_inicio DESC, reserva_id DESC) entrega las filas ya en el orden del ORDER BY
--     y permite detener la lectura a las 20 filas de la pagina (STOPKEY) en vez de ordenar todas las del dominio.
CREATE INDEX ix_perf_reserv_dom_fecha ON perf_reservaciones (dominio_id, fecha_inicio DESC, reserva_id DESC);

BEGIN
  DBMS_STATS.GATHER_TABLE_STATS(USER, 'PERF_BLOQUES',       cascade => TRUE);
  DBMS_STATS.GATHER_TABLE_STATS(USER, 'PERF_RESERVACIONES', cascade => TRUE);
END;
/

PROMPT --- 6. DESPUES Consulta 1 (EXPLAIN PLAN)
EXPLAIN PLAN SET STATEMENT_ID = 'Q1_DESPUES' FOR
SELECT /*+ NO_RESULT_CACHE */ bloque_id, fecha_de_bloque, fecha_inicio, fecha_final, reservado, localidad_id, localidad_nombre
FROM   perf_v_estado_disponibilidad
WHERE  dominio_slug = :slug AND bloque_activo = 1 AND reservado = 0 AND fecha_inicio > CAST(SYSDATE AS TIMESTAMP)
ORDER  BY fecha_de_bloque, fecha_inicio;
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY('PLAN_TABLE', 'Q1_DESPUES', 'TYPICAL'));

PROMPT --- 6b. Consulta 1 reescrita con NOT EXISTS (misma semantica: bloque activo, futuro y sin reservacion no cancelada)
EXPLAIN PLAN SET STATEMENT_ID = 'Q1_REESCRITA' FOR
SELECT /*+ NO_RESULT_CACHE */ b.bloque_id, b.fecha_de_bloque, b.fecha_inicio, b.fecha_final, 0 AS reservado, b.localidad_id, l.nombre AS localidad_nombre
FROM   perf_bloques b
JOIN   localidades l ON l.localidad_id = b.localidad_id
JOIN   dominios d    ON d.dominio_id   = b.dominio_id
WHERE  d.slug = :slug AND b.activo = 1 AND b.fecha_inicio > CAST(SYSDATE AS TIMESTAMP)
  AND  NOT EXISTS (SELECT 1 FROM perf_reservaciones r
                   JOIN estados_reservaciones er ON er.estado_reservacion_id = r.estado_reservacion_id
                   WHERE r.bloque_disponibilidad_id = b.bloque_id AND er.nombre <> 'cancelada')
ORDER  BY b.fecha_de_bloque, b.fecha_inicio;
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY('PLAN_TABLE', 'Q1_REESCRITA', 'BASIC'));

PROMPT --- 7. DESPUES Consulta 2 (EXPLAIN PLAN)
EXPLAIN PLAN SET STATEMENT_ID = 'Q2_DESPUES' FOR
SELECT /*+ NO_RESULT_CACHE */ v.reserva_id, v.dominio_id, v.localidad_id, v.servicio_id, v.localidad_nombre, v.cliente_nombre,
       v.servicio_nombre, v.fecha_inicio, v.fecha_final, v.estado, v.nota_cliente, v.creado_en
FROM   perf_v_detalle_reservaciones v
WHERE  v.dominio_id = :dom AND v.estado = 'confirmada'
ORDER  BY v.fecha_inicio DESC, v.reserva_id DESC
OFFSET 0 ROWS FETCH NEXT 20 ROWS ONLY;
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY('PLAN_TABLE', 'Q2_DESPUES', 'TYPICAL'));

PROMPT === 8. Tamano de las copias y sus indices (listo para excluir de la exportacion de P4)
SELECT segment_name, segment_type, ROUND(bytes/1024/1024, 2) AS mb
FROM   user_segments
WHERE  segment_name LIKE 'PERF\_%' ESCAPE '\' OR segment_name LIKE '%\_PERF\_%' ESCAPE '\'
ORDER  BY bytes DESC;
SELECT ROUND(SUM(bytes)/1024/1024, 2) AS mb_total_perf
FROM   user_segments
WHERE  segment_name LIKE 'PERF\_%' ESCAPE '\' OR segment_name LIKE '%\_PERF\_%' ESCAPE '\';
