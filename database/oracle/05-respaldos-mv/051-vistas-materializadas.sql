-- P4 parte B: crea dos vistas materializadas (resumen por dominio/estado/mes y servicios mas reservados), las refresca y compara contra la consulta directa.
-- Lo ejecuta CITARI (requiere CREATE MATERIALIZED VIEW, ya otorgado en la creacion del usuario). No modifica tablas reales.
-- Orden: despues de la carga de api-dev (01..06). Re-ejecutable: borra y recrea sus propias MV (ignora ORA-12003 si no existen).
SET ECHO ON
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200
SET PAGESIZE 100
SET TIMING OFF
WHENEVER SQLERROR EXIT FAILURE

PROMPT === 1. Recreacion idempotente
BEGIN
  FOR v IN (SELECT 'MV_RESERVAS_DOMINIO_ESTADO_MES' n FROM dual UNION ALL SELECT 'MV_SERVICIOS_MAS_RESERVADOS' FROM dual) LOOP
    BEGIN
      EXECUTE IMMEDIATE 'DROP MATERIALIZED VIEW ' || v.n;
    EXCEPTION WHEN OTHERS THEN
      IF SQLCODE != -12003 THEN RAISE; END IF;   -- -12003: la MV no existe
    END;
  END LOOP;
END;
/

PROMPT === 2. MV 1: reservaciones por dominio, estado y mes (panel de negocio)
CREATE MATERIALIZED VIEW mv_reservas_dominio_estado_mes
  BUILD IMMEDIATE
  REFRESH COMPLETE ON DEMAND
AS
SELECT r.dominio_id,
       d.nombre AS dominio,
       e.nombre AS estado,
       TRUNC(r.fecha_inicio, 'MM') AS mes,
       COUNT(*) AS total_reservas
  FROM reservaciones r
  JOIN dominios d ON d.dominio_id = r.dominio_id
  JOIN estados_reservaciones e ON e.estado_reservacion_id = r.estado_reservacion_id
 GROUP BY r.dominio_id, d.nombre, e.nombre, TRUNC(r.fecha_inicio, 'MM');

PROMPT === 3. MV 2: servicios mas reservados por dominio
CREATE MATERIALIZED VIEW mv_servicios_mas_reservados
  BUILD IMMEDIATE
  REFRESH COMPLETE ON DEMAND
AS
SELECT s.dominio_id,
       s.servicio_id,
       s.nombre AS servicio,
       COUNT(r.reserva_id) AS total_reservas
  FROM servicios s
  LEFT JOIN reservaciones r ON r.servicio_id = s.servicio_id
 GROUP BY s.dominio_id, s.servicio_id, s.nombre;

CREATE INDEX ix_mv_serv_res_dom ON mv_servicios_mas_reservados(dominio_id, total_reservas);

PROMPT === 4. Estado de las MV
SELECT mview_name, refresh_mode, refresh_method, build_mode, staleness, last_refresh_type,
       TO_CHAR(last_refresh_date,'YYYY-MM-DD HH24:MI:SS') AS ultimo_refresco
  FROM user_mviews ORDER BY mview_name;

SELECT 'mv_reservas_dominio_estado_mes' AS mv, COUNT(*) AS filas, SUM(total_reservas) AS suma_reservas FROM mv_reservas_dominio_estado_mes
UNION ALL
SELECT 'mv_servicios_mas_reservados', COUNT(*), SUM(total_reservas) FROM mv_servicios_mas_reservados;

PROMPT === 5. Equivalencia: la MV debe devolver exactamente lo mismo que la consulta directa (0 filas de diferencia)
SELECT COUNT(*) AS filas_distintas_mv1 FROM (
  (SELECT r.dominio_id, d.nombre, e.nombre, TRUNC(r.fecha_inicio,'MM'), COUNT(*)
     FROM reservaciones r JOIN dominios d ON d.dominio_id=r.dominio_id
     JOIN estados_reservaciones e ON e.estado_reservacion_id=r.estado_reservacion_id
    GROUP BY r.dominio_id, d.nombre, e.nombre, TRUNC(r.fecha_inicio,'MM')
   MINUS SELECT dominio_id, dominio, estado, mes, total_reservas FROM mv_reservas_dominio_estado_mes)
  UNION ALL
  (SELECT dominio_id, dominio, estado, mes, total_reservas FROM mv_reservas_dominio_estado_mes
   MINUS SELECT r.dominio_id, d.nombre, e.nombre, TRUNC(r.fecha_inicio,'MM'), COUNT(*)
     FROM reservaciones r JOIN dominios d ON d.dominio_id=r.dominio_id
     JOIN estados_reservaciones e ON e.estado_reservacion_id=r.estado_reservacion_id
    GROUP BY r.dominio_id, d.nombre, e.nombre, TRUNC(r.fecha_inicio,'MM')));

PROMPT === 6. Plan: consulta directa vs MV (MV 2, top 5 servicios del dominio 1)
EXPLAIN PLAN SET STATEMENT_ID='directa' FOR
SELECT s.servicio_id, s.nombre, COUNT(r.reserva_id) AS total_reservas
  FROM servicios s LEFT JOIN reservaciones r ON r.servicio_id = s.servicio_id
 WHERE s.dominio_id = 1
 GROUP BY s.servicio_id, s.nombre
 ORDER BY total_reservas DESC FETCH FIRST 5 ROWS ONLY;
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(NULL,'directa','BASIC +COST'));

EXPLAIN PLAN SET STATEMENT_ID='mv' FOR
SELECT servicio_id, servicio, total_reservas
  FROM mv_servicios_mas_reservados
 WHERE dominio_id = 1
 ORDER BY total_reservas DESC FETCH FIRST 5 ROWS ONLY;
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(NULL,'mv','BASIC +COST'));

PROMPT === 7. Medicion con el mismo metodo: 20000 ejecuciones de cada consulta, tiempo de reloj en centesimas (DBMS_UTILITY.GET_TIME)
DECLARE
  t0 NUMBER; n NUMBER; i PLS_INTEGER;
  N_ITER CONSTANT PLS_INTEGER := 20000;
  t_dir1 NUMBER; t_mv1 NUMBER; t_dir2 NUMBER; t_mv2 NUMBER;
BEGIN
  -- Consulta A: panel de negocio (reservas por dominio/estado/mes) para el dominio 1
  t0 := DBMS_UTILITY.GET_TIME;
  FOR i IN 1..N_ITER LOOP
    SELECT /*+ NO_RESULT_CACHE */ SUM(c) INTO n FROM (
      SELECT COUNT(*) c FROM reservaciones r JOIN dominios d ON d.dominio_id=r.dominio_id
        JOIN estados_reservaciones e ON e.estado_reservacion_id=r.estado_reservacion_id
       WHERE r.dominio_id = 1 GROUP BY e.nombre, TRUNC(r.fecha_inicio,'MM'));
  END LOOP;
  t_dir1 := DBMS_UTILITY.GET_TIME - t0;
  t0 := DBMS_UTILITY.GET_TIME;
  FOR i IN 1..N_ITER LOOP
    SELECT /*+ NO_RESULT_CACHE */ SUM(total_reservas) INTO n FROM mv_reservas_dominio_estado_mes WHERE dominio_id = 1;
  END LOOP;
  t_mv1 := DBMS_UTILITY.GET_TIME - t0;
  -- Consulta B: top 5 de servicios del dominio 1
  t0 := DBMS_UTILITY.GET_TIME;
  FOR i IN 1..N_ITER LOOP
    SELECT /*+ NO_RESULT_CACHE */ SUM(total_reservas) INTO n FROM (
      SELECT COUNT(r.reserva_id) total_reservas FROM servicios s LEFT JOIN reservaciones r ON r.servicio_id=s.servicio_id
       WHERE s.dominio_id = 1 GROUP BY s.servicio_id, s.nombre ORDER BY 1 DESC FETCH FIRST 5 ROWS ONLY);
  END LOOP;
  t_dir2 := DBMS_UTILITY.GET_TIME - t0;
  t0 := DBMS_UTILITY.GET_TIME;
  FOR i IN 1..N_ITER LOOP
    SELECT /*+ NO_RESULT_CACHE */ SUM(total_reservas) INTO n FROM (
      SELECT total_reservas FROM mv_servicios_mas_reservados WHERE dominio_id = 1 ORDER BY total_reservas DESC FETCH FIRST 5 ROWS ONLY);
  END LOOP;
  t_mv2 := DBMS_UTILITY.GET_TIME - t0;
  DBMS_OUTPUT.PUT_LINE('A directa: ' || t_dir1*10 || ' ms | A MV: ' || t_mv1*10 || ' ms (' || N_ITER || ' ejecuciones)');
  DBMS_OUTPUT.PUT_LINE('B directa: ' || t_dir2*10 || ' ms | B MV: ' || t_mv2*10 || ' ms (' || N_ITER || ' ejecuciones)');
END;
/

PROMPT === 8. Refresco: staleness y DBMS_MVIEW.REFRESH sobre una tabla de prueba propia (p4_demo_reservas); las tablas reales no se tocan
BEGIN
  FOR o IN (SELECT 'MATERIALIZED VIEW mv_p4_demo' d FROM dual UNION ALL SELECT 'TABLE p4_demo_reservas PURGE' FROM dual) LOOP
    BEGIN EXECUTE IMMEDIATE 'DROP ' || o.d;
    EXCEPTION WHEN OTHERS THEN IF SQLCODE NOT IN (-12003, -942) THEN RAISE; END IF; END;
  END LOOP;
END;
/
CREATE TABLE p4_demo_reservas AS SELECT reserva_id, dominio_id, estado_reservacion_id FROM reservaciones;
CREATE MATERIALIZED VIEW mv_p4_demo BUILD IMMEDIATE REFRESH COMPLETE ON DEMAND AS
  SELECT dominio_id, COUNT(*) AS total FROM p4_demo_reservas GROUP BY dominio_id;
SELECT 'inicial' AS paso, (SELECT SUM(total) FROM mv_p4_demo) AS total_en_mv, (SELECT COUNT(*) FROM p4_demo_reservas) AS total_en_tabla FROM dual;
INSERT INTO p4_demo_reservas SELECT reserva_id + 100000, dominio_id, estado_reservacion_id FROM reservaciones WHERE ROWNUM <= 10;
COMMIT;
SELECT 'tras insertar 10 filas (sin refrescar)' AS paso, (SELECT SUM(total) FROM mv_p4_demo) AS total_en_mv, (SELECT COUNT(*) FROM p4_demo_reservas) AS total_en_tabla FROM dual;
EXEC DBMS_MVIEW.REFRESH('MV_P4_DEMO', method => 'C', atomic_refresh => TRUE)
SELECT 'tras DBMS_MVIEW.REFRESH' AS paso, (SELECT SUM(total) FROM mv_p4_demo) AS total_en_mv, (SELECT COUNT(*) FROM p4_demo_reservas) AS total_en_tabla FROM dual;
DROP MATERIALIZED VIEW mv_p4_demo;
DROP TABLE p4_demo_reservas PURGE;

PROMPT === 8b. Refresco real de las dos MV del sistema
EXEC DBMS_MVIEW.REFRESH('MV_RESERVAS_DOMINIO_ESTADO_MES', method => 'C', atomic_refresh => TRUE)
EXEC DBMS_MVIEW.REFRESH('MV_SERVICIOS_MAS_RESERVADOS', method => 'C', atomic_refresh => TRUE)
SELECT mview_name, staleness, last_refresh_type, TO_CHAR(last_refresh_date,'YYYY-MM-DD HH24:MI:SS') AS ultimo_refresco
  FROM user_mviews ORDER BY mview_name;

PROMPT === 9. Vista de ejemplo del contenido (dominio 1)
SELECT dominio, estado, TO_CHAR(mes,'YYYY-MM') AS mes, total_reservas
  FROM mv_reservas_dominio_estado_mes WHERE dominio_id = 1 ORDER BY mes, estado FETCH FIRST 8 ROWS ONLY;
SELECT servicio, total_reservas FROM mv_servicios_mas_reservados
 WHERE dominio_id = 1 ORDER BY total_reservas DESC FETCH FIRST 5 ROWS ONLY;
