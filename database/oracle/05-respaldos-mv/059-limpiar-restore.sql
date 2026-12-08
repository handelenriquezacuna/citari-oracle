-- P4 parte A: limpieza de la prueba de restauracion: borra el esquema CITARI_RESTORE y los archivos citari_* de DATA_PUMP_DIR.
-- Lo ejecuta ADMIN. Orden: SOLO al final, cuando la evidencia de 052/053 ya este copiada al informe. No toca el esquema CITARI.
SET ECHO ON
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200
WHENEVER SQLERROR EXIT FAILURE

BEGIN
  EXECUTE IMMEDIATE 'DROP USER citari_restore CASCADE';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE != -1918 THEN RAISE; END IF;   -- -1918: el usuario no existe
END;
/

BEGIN
  FOR f IN (SELECT object_name FROM DBMS_CLOUD.LIST_FILES('DATA_PUMP_DIR')
             WHERE object_name LIKE 'citari\_%' ESCAPE '\') LOOP
    UTL_FILE.FREMOVE('DATA_PUMP_DIR', f.object_name);
    DBMS_OUTPUT.PUT_LINE('borrado: ' || f.object_name);
  END LOOP;
END;
/

SELECT COUNT(*) AS usuario_restore_restante FROM dba_users WHERE username = 'CITARI_RESTORE';
SELECT COUNT(*) AS archivos_citari_restantes FROM DBMS_CLOUD.LIST_FILES('DATA_PUMP_DIR') WHERE object_name LIKE 'citari\_%' ESCAPE '\';
