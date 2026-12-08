-- Crea ROL_SUPERADMIN, ROL_DUENO_DOMINIO y ROL_AUDITOR (Avance 1, seccion 3.4) y los lista desde DBA_ROLES.
-- Se ejecuta como ADMIN. Orden: 2 de 5 (001 -> 005); 099 lo revierte.
-- Re-ejecutable: si el rol existe (ORA-01921) se ignora.
SET VERIFY OFF
WHENEVER SQLERROR EXIT FAILURE

BEGIN
  FOR r IN (SELECT column_value AS rol FROM TABLE(sys.odcivarchar2list(
              'ROL_SUPERADMIN','ROL_DUENO_DOMINIO','ROL_AUDITOR'))) LOOP
    BEGIN
      EXECUTE IMMEDIATE 'CREATE ROLE ' || r.rol;
    EXCEPTION WHEN OTHERS THEN
      IF SQLCODE != -1921 THEN RAISE; END IF;
    END;
  END LOOP;
END;
/

SELECT role FROM dba_roles WHERE role LIKE 'ROL\_%' ESCAPE '\' ORDER BY role;
