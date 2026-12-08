-- Crea USR_SUPERADMIN, USR_DUENO y USR_AUDITOR con perfil, rol y CREATE SESSION (Avance 1, seccion 3.4).
-- Se ejecuta como ADMIN (las contrasenas llegan como &pw_usr_*). Orden: 3 de 5 (001 -> 005); 099 lo revierte.
-- Re-ejecutable: si el usuario existe (ORA-01920) no se recrea ni se cambia su contrasena; solo se reaplica perfil y desbloqueo.
SET VERIFY OFF
SET SERVEROUTPUT ON
WHENEVER SQLERROR EXIT FAILURE

DECLARE
  PROCEDURE crear(p_usr VARCHAR2, p_pw VARCHAR2, p_perfil VARCHAR2, p_rol VARCHAR2) IS
  BEGIN
    BEGIN
      EXECUTE IMMEDIATE 'CREATE USER ' || p_usr || ' IDENTIFIED BY "' || p_pw || '" PROFILE ' || p_perfil;
      DBMS_OUTPUT.PUT_LINE(p_usr || ': creado');
    EXCEPTION WHEN OTHERS THEN
      IF SQLCODE != -1920 THEN RAISE; END IF;
      EXECUTE IMMEDIATE 'ALTER USER ' || p_usr || ' PROFILE ' || p_perfil || ' ACCOUNT UNLOCK';
      DBMS_OUTPUT.PUT_LINE(p_usr || ': ya existia, se reaplica perfil y desbloqueo');
    END;
    EXECUTE IMMEDIATE 'GRANT CREATE SESSION TO ' || p_usr;
    EXECUTE IMMEDIATE 'GRANT ' || p_rol || ' TO ' || p_usr;
    EXECUTE IMMEDIATE 'ALTER USER ' || p_usr || ' DEFAULT ROLE ' || p_rol;
  END;
BEGIN
  crear('USR_SUPERADMIN', '&pw_usr_superadmin', 'PERFIL_ADMINISTRATIVO', 'ROL_SUPERADMIN');
  crear('USR_DUENO',      '&pw_usr_dueno',      'PERFIL_OPERATIVO',      'ROL_DUENO_DOMINIO');
  crear('USR_AUDITOR',    '&pw_usr_auditor',    'PERFIL_ADMINISTRATIVO', 'ROL_AUDITOR');
END;
/

SET PAGESIZE 100 LINESIZE 200
SELECT username, profile, account_status FROM dba_users WHERE username LIKE 'USR\_%' ESCAPE '\' ORDER BY username;
SELECT grantee, granted_role, default_role FROM dba_role_privs WHERE grantee LIKE 'USR\_%' ESCAPE '\' ORDER BY grantee;
SELECT grantee, privilege FROM dba_sys_privs WHERE grantee LIKE 'USR\_%' ESCAPE '\' ORDER BY grantee;
