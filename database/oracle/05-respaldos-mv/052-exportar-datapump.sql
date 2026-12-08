-- P4 parte A: respaldo logico del esquema CITARI con DBMS_DATAPUMP hacia DATA_PUMP_DIR (citari_<fecha>.dmp + .log), sin las tablas PERF_ de P3.
-- Lo ejecuta ADMIN. Orden: despues de 051; antes de 053 (restaurar). Re-ejecutable: borra los archivos del mismo dia (ignora ORA-29283/29291 si no existen).
SET ECHO ON
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200
SET PAGESIZE 100
SET TIMING ON
WHENEVER SQLERROR EXIT FAILURE

PROMPT === 1. Conteo de filas de CITARI al momento del respaldo (total esperado 1.500 en las 24 tablas)
SELECT table_name, num_rows FROM all_tables WHERE owner = 'CITARI' AND table_name NOT LIKE 'PERF\_%' ESCAPE '\' AND table_name NOT LIKE 'MV\_%' ESCAPE '\' AND table_name NOT LIKE 'P4\_%' ESCAPE '\' ORDER BY 1;

PROMPT === 2. Exportacion SCHEMA de CITARI (excluye PERF_*)
DECLARE
  v_fecha  VARCHAR2(8)   := TO_CHAR(SYSDATE, 'YYYYMMDD');
  v_dump   VARCHAR2(60)  := 'citari_' || v_fecha || '.dmp';
  v_log    VARCHAR2(60)  := 'citari_' || v_fecha || '.log';
  v_job    VARCHAR2(60)  := 'P4_EXP_' || TO_CHAR(SYSDATE, 'YYYYMMDDHH24MISS');
  h        NUMBER;
  v_estado VARCHAR2(30);
BEGIN
  -- Re-ejecucion: borrar archivos previos del mismo dia
  FOR f IN (SELECT column_value AS nombre FROM TABLE(sys.odcivarchar2list(v_dump, v_log))) LOOP
    BEGIN
      UTL_FILE.FREMOVE('DATA_PUMP_DIR', f.nombre);
    EXCEPTION WHEN OTHERS THEN
      IF SQLCODE NOT IN (-29283, -29291) THEN RAISE; END IF;   -- el archivo no existe
    END;
  END LOOP;

  h := DBMS_DATAPUMP.OPEN(operation => 'EXPORT', job_mode => 'SCHEMA', job_name => v_job);
  DBMS_DATAPUMP.ADD_FILE(h, v_dump, 'DATA_PUMP_DIR', filetype => DBMS_DATAPUMP.KU$_FILE_TYPE_DUMP_FILE);
  DBMS_DATAPUMP.ADD_FILE(h, v_log,  'DATA_PUMP_DIR', filetype => DBMS_DATAPUMP.KU$_FILE_TYPE_LOG_FILE);
  DBMS_DATAPUMP.METADATA_FILTER(h, 'SCHEMA_EXPR', 'IN (''CITARI'')');
  DBMS_DATAPUMP.METADATA_FILTER(h, 'NAME_EXPR', 'NOT LIKE ''PERF\_%'' ESCAPE ''\''', 'TABLE');
  -- Cifrado transparente con la llave maestra de la base (sin contrasena que custodiar en el repo)
  DBMS_DATAPUMP.SET_PARAMETER(h, 'ENCRYPTION', 'ALL');
  DBMS_DATAPUMP.SET_PARAMETER(h, 'ENCRYPTION_MODE', 'TRANSPARENT');
  DBMS_DATAPUMP.START_JOB(h);
  DBMS_DATAPUMP.WAIT_FOR_JOB(h, v_estado);
  DBMS_OUTPUT.PUT_LINE('Trabajo ' || v_job || ' terminado con estado: ' || v_estado);
  IF v_estado != 'COMPLETED' THEN RAISE_APPLICATION_ERROR(-20001, 'Exportacion no completada: ' || v_estado); END IF;
END;
/

PROMPT === 3. Archivos generados en DATA_PUMP_DIR
COLUMN object_name FORMAT A40
SELECT object_name, bytes, TO_CHAR(last_modified,'YYYY-MM-DD HH24:MI:SS') AS modificado
  FROM DBMS_CLOUD.LIST_FILES('DATA_PUMP_DIR')
 WHERE object_name LIKE 'citari\_%' ESCAPE '\' ORDER BY object_name;

PROMPT === 4. Bitacora del trabajo (lineas con objetos exportados y resumen)
DECLARE
  f UTL_FILE.FILE_TYPE; l VARCHAR2(1000); n PLS_INTEGER := 0;
BEGIN
  f := UTL_FILE.FOPEN('DATA_PUMP_DIR', 'citari_' || TO_CHAR(SYSDATE,'YYYYMMDD') || '.log', 'r', 1000);
  LOOP
    UTL_FILE.GET_LINE(f, l);
    IF l LIKE '%exported%' OR l LIKE '%Job%' OR l LIKE '%Dump file%' OR l LIKE '%citari_%' OR l LIKE '%ORA-%' THEN
      DBMS_OUTPUT.PUT_LINE(l); n := n + 1;
    END IF;
  END LOOP;
EXCEPTION WHEN NO_DATA_FOUND THEN UTL_FILE.FCLOSE(f);
END;
/
