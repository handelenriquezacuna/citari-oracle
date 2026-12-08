-- 99-verificar.sql: verificación posterior a la carga (lo corre `make adb-check` como CITARI).
-- Debe mostrar 24 tablas con filas y 0 objetos inválidos.
SET FEEDBACK OFF
SET PAGESIZE 200
SET LINESIZE 160
SET SERVEROUTPUT ON

PROMPT === Filas por tabla (requisito del curso: 50 a 150 por tabla) ===
DECLARE
  n NUMBER;
  fuera NUMBER := 0;
BEGIN
  FOR t IN (SELECT table_name FROM user_tables ORDER BY table_name) LOOP
    EXECUTE IMMEDIATE 'SELECT COUNT(*) FROM "' || t.table_name || '"' INTO n;
    IF n NOT BETWEEN 50 AND 150 THEN fuera := fuera + 1; END IF;
    DBMS_OUTPUT.PUT_LINE(RPAD(t.table_name, 32) || LPAD(n, 6)
      || CASE WHEN n NOT BETWEEN 50 AND 150 THEN '   <- fuera de 50..150' END);
  END LOOP;
  DBMS_OUTPUT.PUT_LINE('Tablas fuera del rango 50..150: ' || fuera);
END;
/

PROMPT === Objetos por tipo ===
SELECT object_type, COUNT(*) AS total,
       SUM(CASE WHEN status <> 'VALID' THEN 1 ELSE 0 END) AS invalidos
  FROM user_objects
 WHERE object_type IN ('TABLE','VIEW','FUNCTION','PROCEDURE','PACKAGE','PACKAGE BODY','TRIGGER','INDEX','SEQUENCE')
 GROUP BY object_type
 ORDER BY object_type;

PROMPT === Objetos invalidos (debe quedar vacio) ===
SELECT object_type, object_name FROM user_objects WHERE status <> 'VALID' ORDER BY 1, 2;
