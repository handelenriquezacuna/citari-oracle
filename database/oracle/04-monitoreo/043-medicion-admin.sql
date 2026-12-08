-- 043: mide lecturas logicas y tiempo de las consultas de 042 sobre CITARI.PERF_* (20 ejecuciones por variante) y muestra el plan real con A-Rows y Buffers.
-- Lo ejecuta ADMIN (necesita V$SQL y V$SQL_PLAN_STATISTICS_ALL, que CITARI no tiene). Orden: despues de 042-optimizacion.sql.
-- ANTES = indices nuevos INVISIBLE (el optimizador no los ve); DESPUES = VISIBLE. Deja los indices VISIBLE al terminar. Re-ejecutable.
SET PAGESIZE 200
SET LINESIZE 220
SET FEEDBACK OFF
SET SERVEROUTPUT ON
SET VERIFY OFF
COLUMN plan_table_output FORMAT A200
ALTER SESSION SET result_cache_mode = MANUAL;
ALTER SESSION SET statistics_level = ALL;

PROMPT ===== ESTADO ANTES: indices nuevos invisibles =====
ALTER INDEX citari.ix_perf_bloques_dom_act_fecha INVISIBLE;
ALTER INDEX citari.ix_perf_reserv_dom_fecha INVISIBLE;

PROMPT --- Q1_ORIGINAL_ANTES
DECLARE
  v_slug VARCHAR2(100); v_dom NUMBER := 7;
BEGIN
  SELECT slug INTO v_slug FROM citari.dominios WHERE dominio_id = v_dom;
  FOR i IN 1 .. 20 LOOP
    FOR r IN (
        SELECT /*+ GATHER_PLAN_STATISTICS NO_RESULT_CACHE */ 'Q1_ORIGINAL_ANTES' AS etiqueta, bloque_id, fecha_de_bloque, fecha_inicio, fecha_final, reservado, localidad_id, localidad_nombre
        FROM   citari.perf_v_estado_disponibilidad
        WHERE  dominio_slug = v_slug AND bloque_activo = 1 AND reservado = 0 AND fecha_inicio > CAST(SYSDATE AS TIMESTAMP)
        ORDER  BY fecha_de_bloque, fecha_inicio
    ) LOOP NULL; END LOOP;
  END LOOP;
END;
/
@@043-resumen.sql Q1_ORIGINAL_ANTES

PROMPT --- Q1_REESCRITA_ANTES
DECLARE
  v_slug VARCHAR2(100); v_dom NUMBER := 7;
BEGIN
  SELECT slug INTO v_slug FROM citari.dominios WHERE dominio_id = v_dom;
  FOR i IN 1 .. 20 LOOP
    FOR r IN (
        SELECT /*+ GATHER_PLAN_STATISTICS NO_RESULT_CACHE */ 'Q1_REESCRITA_ANTES' AS etiqueta, b.bloque_id, b.fecha_de_bloque, b.fecha_inicio, b.fecha_final, 0 AS reservado, b.localidad_id, l.nombre AS localidad_nombre
        FROM   citari.perf_bloques b
        JOIN   citari.localidades l ON l.localidad_id = b.localidad_id
        JOIN   citari.dominios d    ON d.dominio_id   = b.dominio_id
        WHERE  d.slug = v_slug AND b.activo = 1 AND b.fecha_inicio > CAST(SYSDATE AS TIMESTAMP)
          AND  NOT EXISTS (SELECT 1 FROM citari.perf_reservaciones r
                           JOIN citari.estados_reservaciones er ON er.estado_reservacion_id = r.estado_reservacion_id
                           WHERE r.bloque_disponibilidad_id = b.bloque_id AND er.nombre <> 'cancelada')
        ORDER  BY b.fecha_de_bloque, b.fecha_inicio
    ) LOOP NULL; END LOOP;
  END LOOP;
END;
/
@@043-resumen.sql Q1_REESCRITA_ANTES

PROMPT --- Q2_ORIGINAL_ANTES
DECLARE
  v_slug VARCHAR2(100); v_dom NUMBER := 7;
BEGIN
  SELECT slug INTO v_slug FROM citari.dominios WHERE dominio_id = v_dom;
  FOR i IN 1 .. 20 LOOP
    FOR r IN (
        SELECT /*+ GATHER_PLAN_STATISTICS NO_RESULT_CACHE */ 'Q2_ORIGINAL_ANTES' AS etiqueta, v.reserva_id, v.dominio_id, v.localidad_id, v.servicio_id, v.localidad_nombre, v.cliente_nombre,
               v.servicio_nombre, v.fecha_inicio, v.fecha_final, v.estado, v.nota_cliente, v.creado_en
        FROM   citari.perf_v_detalle_reservaciones v
        WHERE  v.dominio_id = v_dom AND v.estado = 'confirmada'
        ORDER  BY v.fecha_inicio DESC, v.reserva_id DESC
        OFFSET 0 ROWS FETCH NEXT 20 ROWS ONLY
    ) LOOP NULL; END LOOP;
  END LOOP;
END;
/
@@043-resumen.sql Q2_ORIGINAL_ANTES

PROMPT ===== ESTADO DESPUES: indices nuevos visibles =====
ALTER INDEX citari.ix_perf_bloques_dom_act_fecha VISIBLE;
ALTER INDEX citari.ix_perf_reserv_dom_fecha VISIBLE;

PROMPT --- Q1_ORIGINAL_DESPUES
DECLARE
  v_slug VARCHAR2(100); v_dom NUMBER := 7;
BEGIN
  SELECT slug INTO v_slug FROM citari.dominios WHERE dominio_id = v_dom;
  FOR i IN 1 .. 20 LOOP
    FOR r IN (
        SELECT /*+ GATHER_PLAN_STATISTICS NO_RESULT_CACHE */ 'Q1_ORIGINAL_DESPUES' AS etiqueta, bloque_id, fecha_de_bloque, fecha_inicio, fecha_final, reservado, localidad_id, localidad_nombre
        FROM   citari.perf_v_estado_disponibilidad
        WHERE  dominio_slug = v_slug AND bloque_activo = 1 AND reservado = 0 AND fecha_inicio > CAST(SYSDATE AS TIMESTAMP)
        ORDER  BY fecha_de_bloque, fecha_inicio
    ) LOOP NULL; END LOOP;
  END LOOP;
END;
/
@@043-resumen.sql Q1_ORIGINAL_DESPUES

PROMPT --- Q1_REESCRITA_DESPUES
DECLARE
  v_slug VARCHAR2(100); v_dom NUMBER := 7;
BEGIN
  SELECT slug INTO v_slug FROM citari.dominios WHERE dominio_id = v_dom;
  FOR i IN 1 .. 20 LOOP
    FOR r IN (
        SELECT /*+ GATHER_PLAN_STATISTICS NO_RESULT_CACHE */ 'Q1_REESCRITA_DESPUES' AS etiqueta, b.bloque_id, b.fecha_de_bloque, b.fecha_inicio, b.fecha_final, 0 AS reservado, b.localidad_id, l.nombre AS localidad_nombre
        FROM   citari.perf_bloques b
        JOIN   citari.localidades l ON l.localidad_id = b.localidad_id
        JOIN   citari.dominios d    ON d.dominio_id   = b.dominio_id
        WHERE  d.slug = v_slug AND b.activo = 1 AND b.fecha_inicio > CAST(SYSDATE AS TIMESTAMP)
          AND  NOT EXISTS (SELECT 1 FROM citari.perf_reservaciones r
                           JOIN citari.estados_reservaciones er ON er.estado_reservacion_id = r.estado_reservacion_id
                           WHERE r.bloque_disponibilidad_id = b.bloque_id AND er.nombre <> 'cancelada')
        ORDER  BY b.fecha_de_bloque, b.fecha_inicio
    ) LOOP NULL; END LOOP;
  END LOOP;
END;
/
@@043-resumen.sql Q1_REESCRITA_DESPUES

PROMPT --- Q2_ORIGINAL_DESPUES
DECLARE
  v_slug VARCHAR2(100); v_dom NUMBER := 7;
BEGIN
  SELECT slug INTO v_slug FROM citari.dominios WHERE dominio_id = v_dom;
  FOR i IN 1 .. 20 LOOP
    FOR r IN (
        SELECT /*+ GATHER_PLAN_STATISTICS NO_RESULT_CACHE */ 'Q2_ORIGINAL_DESPUES' AS etiqueta, v.reserva_id, v.dominio_id, v.localidad_id, v.servicio_id, v.localidad_nombre, v.cliente_nombre,
               v.servicio_nombre, v.fecha_inicio, v.fecha_final, v.estado, v.nota_cliente, v.creado_en
        FROM   citari.perf_v_detalle_reservaciones v
        WHERE  v.dominio_id = v_dom AND v.estado = 'confirmada'
        ORDER  BY v.fecha_inicio DESC, v.reserva_id DESC
        OFFSET 0 ROWS FETCH NEXT 20 ROWS ONLY
    ) LOOP NULL; END LOOP;
  END LOOP;
END;
/
@@043-resumen.sql Q2_ORIGINAL_DESPUES
