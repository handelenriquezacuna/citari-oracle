-- P4 parte A: restaura el dump de 052 en un esquema NUEVO CITARI_RESTORE (REMAP_SCHEMA; nunca sobre CITARI), compara conteos, simula una perdida y la recupera.
-- Lo ejecuta ADMIN. Orden: despues de 052; el limpiado es 059. Re-ejecutable: recrea CITARI_RESTORE desde cero (ignora ORA-01918 si no existe).
SET ECHO ON
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200
SET PAGESIZE 100
SET TIMING OFF
WHENEVER SQLERROR EXIT FAILURE

PROMPT === 1. Dump mas reciente en DATA_PUMP_DIR
COLUMN object_name FORMAT A40
SELECT object_name, bytes, TO_CHAR(last_modified,'YYYY-MM-DD HH24:MI:SS') AS modificado
  FROM DBMS_CLOUD.LIST_FILES('DATA_PUMP_DIR')
 WHERE object_name LIKE 'citari\_%.dmp' ESCAPE '\' ORDER BY last_modified DESC FETCH FIRST 1 ROWS ONLY;

PROMPT === 2. Esquema destino CITARI_RESTORE (sin contrasena: NO AUTHENTICATION, y cuenta bloqueada al final)
BEGIN
  BEGIN
    EXECUTE IMMEDIATE 'DROP USER citari_restore CASCADE';
  EXCEPTION WHEN OTHERS THEN
    IF SQLCODE != -1918 THEN RAISE; END IF;   -- -1918: el usuario no existe
  END;
  EXECUTE IMMEDIATE 'CREATE USER citari_restore NO AUTHENTICATION QUOTA UNLIMITED ON data';
END;
/

PROMPT === 3. Import SCHEMA con REMAP_SCHEMA CITARI -> CITARI_RESTORE (sin grants a otros usuarios)
DECLARE
  v_dump   VARCHAR2(200);
  v_job    VARCHAR2(60) := 'P4_IMP_' || TO_CHAR(SYSDATE, 'YYYYMMDDHH24MISS');
  h        NUMBER;
  v_estado VARCHAR2(30);
BEGIN
  SELECT object_name INTO v_dump FROM (
    SELECT object_name FROM DBMS_CLOUD.LIST_FILES('DATA_PUMP_DIR')
     WHERE object_name LIKE 'citari\_%.dmp' ESCAPE '\' ORDER BY last_modified DESC) WHERE ROWNUM = 1;
  BEGIN UTL_FILE.FREMOVE('DATA_PUMP_DIR', 'citari_restore.log');
  EXCEPTION WHEN OTHERS THEN IF SQLCODE NOT IN (-29283, -29291) THEN RAISE; END IF; END;

  h := DBMS_DATAPUMP.OPEN(operation => 'IMPORT', job_mode => 'SCHEMA', job_name => v_job);
  DBMS_DATAPUMP.ADD_FILE(h, v_dump, 'DATA_PUMP_DIR', filetype => DBMS_DATAPUMP.KU$_FILE_TYPE_DUMP_FILE);
  DBMS_DATAPUMP.ADD_FILE(h, 'citari_restore.log', 'DATA_PUMP_DIR', filetype => DBMS_DATAPUMP.KU$_FILE_TYPE_LOG_FILE);
  DBMS_DATAPUMP.METADATA_REMAP(h, 'REMAP_SCHEMA', 'CITARI', 'CITARI_RESTORE');
  DBMS_DATAPUMP.METADATA_FILTER(h, 'EXCLUDE_PATH_EXPR', 'IN (''OBJECT_GRANT'')');
  DBMS_DATAPUMP.START_JOB(h);
  DBMS_DATAPUMP.WAIT_FOR_JOB(h, v_estado);
  DBMS_OUTPUT.PUT_LINE('Dump: ' || v_dump || ' | trabajo ' || v_job || ' terminado con estado: ' || v_estado);
  IF v_estado != 'COMPLETED' THEN RAISE_APPLICATION_ERROR(-20002, 'Import no completado: ' || v_estado); END IF;
END;
/

PROMPT === 4. Bloqueo de la cuenta de restauracion
ALTER USER citari_restore ACCOUNT LOCK;
SELECT username, account_status, authentication_type FROM dba_users WHERE username IN ('CITARI','CITARI_RESTORE') ORDER BY 1;

PROMPT === 5. Conteo por tabla: CITARI (original) vs CITARI_RESTORE (excluye PERF_* de P3; MV_* y CLIENTES_DATOS_SENSIBLES si existen)
DECLARE
  a NUMBER; b NUMBER; ta NUMBER := 0; tb NUMBER := 0; dif PLS_INTEGER := 0;
BEGIN
  DBMS_OUTPUT.PUT_LINE(RPAD('TABLA', 34) || LPAD('CITARI', 8) || LPAD('RESTORE', 9) || '  OK');
  FOR t IN (SELECT table_name FROM all_tables WHERE owner = 'CITARI' AND table_name NOT LIKE 'PERF\_%' ESCAPE '\' AND table_name NOT LIKE 'P4\_%' ESCAPE '\' ORDER BY table_name) LOOP
    EXECUTE IMMEDIATE 'SELECT COUNT(*) FROM citari."' || t.table_name || '"' INTO a;
    EXECUTE IMMEDIATE 'SELECT COUNT(*) FROM citari_restore."' || t.table_name || '"' INTO b;
    ta := ta + a; tb := tb + b;
    IF a != b THEN dif := dif + 1; END IF;
    DBMS_OUTPUT.PUT_LINE(RPAD(t.table_name, 34) || LPAD(a, 8) || LPAD(b, 9) || '  ' || CASE WHEN a = b THEN 'si' ELSE 'NO' END);
  END LOOP;
  DBMS_OUTPUT.PUT_LINE('(el total incluye 200 filas de las 2 MV de 051 y 50 de CLIENTES_DATOS_SENSIBLES (P2); las 24 tablas base de api-dev suman 1.500)');
  DBMS_OUTPUT.PUT_LINE(RPAD('TOTAL', 34) || LPAD(ta, 8) || LPAD(tb, 9) || '  tablas con diferencia: ' || dif);
END;
/

PROMPT === 6. Simulacion de perdida: se borran 100 de 150 filas de CODIGOS_DE_RASTREOS, solo en CITARI_RESTORE
SELECT 'antes del borrado' AS paso, COUNT(*) AS filas FROM citari_restore.codigos_de_rastreos;
DELETE FROM citari_restore.codigos_de_rastreos WHERE ROWNUM <= 100;
COMMIT;
SELECT 'tras la perdida' AS paso, COUNT(*) AS filas FROM citari_restore.codigos_de_rastreos;

PROMPT === 7. Recuperacion: re-import SOLO de esa tabla con TABLE_EXISTS_ACTION=REPLACE desde el dump
DECLARE
  v_dump   VARCHAR2(200);
  v_job    VARCHAR2(60) := 'P4_IMPT_' || TO_CHAR(SYSDATE, 'YYYYMMDDHH24MISS');
  h        NUMBER;
  v_estado VARCHAR2(30);
BEGIN
  SELECT object_name INTO v_dump FROM (
    SELECT object_name FROM DBMS_CLOUD.LIST_FILES('DATA_PUMP_DIR')
     WHERE object_name LIKE 'citari\_%.dmp' ESCAPE '\' ORDER BY last_modified DESC) WHERE ROWNUM = 1;
  BEGIN UTL_FILE.FREMOVE('DATA_PUMP_DIR', 'citari_restore_tabla.log');
  EXCEPTION WHEN OTHERS THEN IF SQLCODE NOT IN (-29283, -29291) THEN RAISE; END IF; END;

  h := DBMS_DATAPUMP.OPEN(operation => 'IMPORT', job_mode => 'TABLE', job_name => v_job);
  DBMS_DATAPUMP.ADD_FILE(h, v_dump, 'DATA_PUMP_DIR', filetype => DBMS_DATAPUMP.KU$_FILE_TYPE_DUMP_FILE);
  DBMS_DATAPUMP.ADD_FILE(h, 'citari_restore_tabla.log', 'DATA_PUMP_DIR', filetype => DBMS_DATAPUMP.KU$_FILE_TYPE_LOG_FILE);
  DBMS_DATAPUMP.METADATA_FILTER(h, 'SCHEMA_EXPR', 'IN (''CITARI'')');
  DBMS_DATAPUMP.METADATA_FILTER(h, 'NAME_EXPR', 'IN (''CODIGOS_DE_RASTREOS'')');
  DBMS_DATAPUMP.METADATA_REMAP(h, 'REMAP_SCHEMA', 'CITARI', 'CITARI_RESTORE');
  DBMS_DATAPUMP.METADATA_FILTER(h, 'EXCLUDE_PATH_EXPR', 'IN (''OBJECT_GRANT'')');
  DBMS_DATAPUMP.SET_PARAMETER(h, 'TABLE_EXISTS_ACTION', 'REPLACE');
  DBMS_DATAPUMP.START_JOB(h);
  DBMS_DATAPUMP.WAIT_FOR_JOB(h, v_estado);
  DBMS_OUTPUT.PUT_LINE('Trabajo ' || v_job || ' terminado con estado: ' || v_estado);
  IF v_estado != 'COMPLETED' THEN RAISE_APPLICATION_ERROR(-20003, 'Import de tabla no completado: ' || v_estado); END IF;
END;
/
SELECT 'tras la recuperacion' AS paso,
       (SELECT COUNT(*) FROM citari_restore.codigos_de_rastreos) AS filas_restore,
       (SELECT COUNT(*) FROM citari.codigos_de_rastreos) AS filas_citari,
       (SELECT COUNT(*) FROM (SELECT * FROM citari.codigos_de_rastreos MINUS SELECT * FROM citari_restore.codigos_de_rastreos)) AS filas_distintas
  FROM dual;

PROMPT === 8. Estado final: cuenta bloqueada, CITARI intacta
SELECT username, account_status FROM dba_users WHERE username = 'CITARI_RESTORE';
SELECT 'CITARI.codigos_de_rastreos (original, sin tocar)' AS dato, COUNT(*) AS filas FROM citari.codigos_de_rastreos;
