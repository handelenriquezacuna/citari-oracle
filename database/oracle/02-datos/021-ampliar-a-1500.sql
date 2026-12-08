-- 021-ampliar-a-1500.sql: amplía la carga inicial a 1.500 filas, como se entregó en el Avance 1
--   (150 en bloques_de_disponibilidad, reservaciones y codigos_de_rastreos; 50 en las otras 21 tablas).
-- Ejecuta: CITARI. Orden: después de api-dev 01..06 (make adb-init). Re-ejecutable: si ya hay 150
--   reservaciones no hace nada. Uso: make adb-sql AS=CITARI FILE=02-datos/021-ampliar-a-1500.sql
--
-- Diseño de los 100 registros nuevos (coherentes con las FK y los triggers):
--   * 100 bloques nuevos, uno por día desde el 2026-11-16, en la sede de cada dominio (rotando los 50).
--   * 100 reservaciones: 20 canceladas (sin bloque: su turno queda libre) y 80 con bloque. El estado
--     sigue la fecha respecto del 2026-12-07: pasadas = completada; futuras = pendiente, confirmada
--     o reagendada. El cliente, el servicio y la sede pertenecen siempre al mismo dominio.
--   * codigos_de_rastreos sube a 150 solo: lo genera tr_reservaciones_generar_rastreo.
--   * tr_reservaciones_auditar_insert se desactiva durante la carga (es carga histórica, no actividad
--     de usuarios) para que registros quede en 50; se reactiva al final aunque haya error.
SET SERVEROUTPUT ON
SET FEEDBACK OFF

DECLARE
  TYPE t_num IS TABLE OF NUMBER INDEX BY PLS_INTEGER;
  v_dom t_num; v_loc t_num; v_cli t_num; v_srv t_num; v_dur t_num;
  v_actual      NUMBER;
  v_bloque      NUMBER;
  v_estado      NUMBER;
  v_fecha       DATE;
  v_ini         TIMESTAMP;
  v_fin         TIMESTAMP;
  k             PLS_INTEGER;
  c_referencia  CONSTANT DATE := DATE '2026-12-07';
  FUNCTION estado(p_nombre VARCHAR2) RETURN NUMBER IS
    v NUMBER;
  BEGIN
    SELECT estado_reservacion_id INTO v FROM estados_reservaciones WHERE nombre = p_nombre;
    RETURN v;
  END;
BEGIN
  SELECT COUNT(*) INTO v_actual FROM reservaciones;
  IF v_actual >= 150 THEN
    DBMS_OUTPUT.PUT_LINE('[021] ya ampliado: reservaciones=' || v_actual || '; no se hace nada');
    RETURN;
  END IF;

  -- Una sede, un cliente y un servicio por dominio (el de menor id), solo dominios que tienen los tres.
  SELECT d.dominio_id,
         (SELECT MIN(l.localidad_id) FROM localidades l WHERE l.dominio_id = d.dominio_id),
         (SELECT MIN(c.cliente_id)   FROM clientes c    WHERE c.dominio_id = d.dominio_id),
         (SELECT MIN(s.servicio_id)  FROM servicios s   WHERE s.dominio_id = d.dominio_id)
    BULK COLLECT INTO v_dom, v_loc, v_cli, v_srv
    FROM dominios d
   WHERE EXISTS (SELECT 1 FROM localidades l WHERE l.dominio_id = d.dominio_id)
     AND EXISTS (SELECT 1 FROM clientes c    WHERE c.dominio_id = d.dominio_id)
     AND EXISTS (SELECT 1 FROM servicios s   WHERE s.dominio_id = d.dominio_id)
   ORDER BY d.dominio_id;
  FOR j IN 1 .. v_dom.COUNT LOOP
    SELECT NVL(duracion_minutos, 60) INTO v_dur(j) FROM servicios WHERE servicio_id = v_srv(j);
  END LOOP;

  EXECUTE IMMEDIATE 'ALTER TRIGGER tr_reservaciones_auditar_insert DISABLE';

  FOR i IN 1 .. 100 LOOP
    k       := MOD(i - 1, v_dom.COUNT) + 1;
    v_fecha := DATE '2026-11-16' + (i - 1);
    v_ini   := CAST(v_fecha AS TIMESTAMP) + NUMTODSINTERVAL(9 + MOD(i, 8), 'HOUR');
    v_fin   := v_ini + NUMTODSINTERVAL(v_dur(k), 'MINUTE');

    INSERT INTO bloques_de_disponibilidad (dominio_id, localidad_id, fecha_de_bloque, fecha_inicio, fecha_final, activo)
    VALUES (v_dom(k), v_loc(k), v_fecha, v_ini, v_fin, 1)
    RETURNING bloque_disponibilidad_id INTO v_bloque;

    IF MOD(i, 5) = 0 THEN
      v_estado := estado('cancelada');
      v_bloque := NULL;                       -- turno liberado, como hace tr_liberar_bloque_al_cancelar
    ELSIF v_fecha < c_referencia THEN
      v_estado := estado('completada');
    ELSIF MOD(i, 7) = 0 THEN
      v_estado := estado('reagendada');
    ELSIF MOD(i, 3) = 0 THEN
      v_estado := estado('pendiente');
    ELSE
      v_estado := estado('confirmada');
    END IF;

    INSERT INTO reservaciones (dominio_id, cliente_id, servicio_id, localidad_id, bloque_disponibilidad_id,
                               estado_reservacion_id, fecha_inicio, fecha_final, nota_interna)
    VALUES (v_dom(k), v_cli(k), v_srv(k), v_loc(k), v_bloque,
            v_estado, v_ini, v_fin, 'Carga inicial Avance 1 (ampliacion a 1500 filas)');
  END LOOP;

  EXECUTE IMMEDIATE 'ALTER TRIGGER tr_reservaciones_auditar_insert ENABLE';
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('[021] agregados 100 bloques y 100 reservaciones (codigos por trigger)');
EXCEPTION
  WHEN OTHERS THEN
    ROLLBACK;
    EXECUTE IMMEDIATE 'ALTER TRIGGER tr_reservaciones_auditar_insert ENABLE';
    RAISE;
END;
/

PROMPT === Conteos tras la ampliacion ===
SELECT 'bloques_de_disponibilidad' AS tabla, COUNT(*) AS filas FROM bloques_de_disponibilidad
UNION ALL SELECT 'reservaciones',       COUNT(*) FROM reservaciones
UNION ALL SELECT 'codigos_de_rastreos', COUNT(*) FROM codigos_de_rastreos
UNION ALL SELECT 'registros',           COUNT(*) FROM registros;
