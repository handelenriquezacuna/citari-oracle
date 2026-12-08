-- 99-recompilar-y-verificar.sql: recompila el esquema CITARI y verifica el estado final de la entrega.
-- Se ejecuta como CITARI. Orden: último paso de `make adb-entrega-final` (después de P1-P4).
-- Por qué: los cambios de estructura de un script (FK nueva hacia clientes, políticas de redacción)
--   invalidan vistas y procedimientos que dependen de esas tablas; Oracle los recompila al usarlos,
--   pero aquí se recompilan de forma explícita para que la verificación muestre 0 inválidos.
SET SERVEROUTPUT ON
SET FEEDBACK OFF
SET PAGESIZE 200
SET LINESIZE 160

BEGIN
  DBMS_UTILITY.COMPILE_SCHEMA(schema => 'CITARI', compile_all => FALSE);
END;
/

PROMPT === Filas de las 24 tablas del modelo (Avance 1: 1.500 en total) ===
DECLARE
  n NUMBER; total NUMBER := 0;
BEGIN
  FOR t IN (SELECT table_name FROM user_tables
             WHERE table_name NOT LIKE 'PERF\_%' ESCAPE '\'
               AND table_name NOT IN ('CLIENTES_DATOS_SENSIBLES')
               AND table_name NOT IN (SELECT mview_name FROM user_mviews)
             ORDER BY table_name) LOOP
    EXECUTE IMMEDIATE 'SELECT COUNT(*) FROM "' || t.table_name || '"' INTO n;
    total := total + n;
    DBMS_OUTPUT.PUT_LINE(RPAD(t.table_name, 32) || LPAD(n, 6));
  END LOOP;
  DBMS_OUTPUT.PUT_LINE(RPAD('TOTAL', 32) || LPAD(total, 6));
END;
/

PROMPT === Objetos de la entrega final ===
SELECT object_type, COUNT(*) AS total, SUM(CASE WHEN status <> 'VALID' THEN 1 ELSE 0 END) AS invalidos
  FROM user_objects
 WHERE object_type IN ('TABLE','VIEW','MATERIALIZED VIEW','FUNCTION','PROCEDURE','TRIGGER','INDEX')
 GROUP BY object_type ORDER BY object_type;

PROMPT === Objetos invalidos (debe quedar vacio) ===
SELECT object_type, object_name FROM user_objects WHERE status <> 'VALID' ORDER BY 1, 2;
