-- Otorga EXECUTE del paquete y SELECT de la vista descifrada a ROL_SUPERADMIN (nunca a ROL_AUDITOR).
-- Lo ejecuta ADMIN. Orden: 3 de 3; re-ejecutar cuando P1 haya creado los roles (si no existen, avisa y sigue).
-- Re-ejecutable: los GRANT son idempotentes.
SET DEFINE OFF
SET SERVEROUTPUT ON
WHENEVER SQLERROR EXIT FAILURE

DECLARE
  v_n NUMBER;
BEGIN
  SELECT COUNT(*) INTO v_n FROM dba_roles WHERE role = 'ROL_SUPERADMIN';
  IF v_n = 0 THEN
    DBMS_OUTPUT.PUT_LINE('PENDIENTE: ROL_SUPERADMIN no existe aun; re-ejecutar este script despues de P1.');
  ELSE
    EXECUTE IMMEDIATE 'GRANT EXECUTE ON citari_sec.pkg_cifrado TO rol_superadmin';
    EXECUTE IMMEDIATE 'GRANT SELECT ON citari.v_clientes_sensibles_descifrado TO rol_superadmin';
    DBMS_OUTPUT.PUT_LINE('OK: grants otorgados a ROL_SUPERADMIN.');
  END IF;
END;
/

SELECT grantee, table_name, privilege FROM dba_tab_privs
 WHERE (owner = 'CITARI_SEC') OR (owner = 'CITARI' AND table_name IN ('V_CLIENTES_SENSIBLES_DESCIFRADO','CLIENTES_DATOS_SENSIBLES'))
 ORDER BY table_name, grantee;
