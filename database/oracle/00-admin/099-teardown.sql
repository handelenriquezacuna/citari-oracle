-- Revierte 001-005: desactiva y elimina politicas POL_CITARI_*, revoca grants de tablas, elimina usuarios, roles y perfiles.
-- Se ejecuta como ADMIN. Orden: al final (099); despues 001 -> 005 vuelve a dejar todo igual.
-- Re-ejecutable: cada paso comprueba antes que el objeto exista (sin ORA- si ya no esta).
SET VERIFY OFF
SET SERVEROUTPUT ON
WHENEVER SQLERROR EXIT FAILURE

-- 1) Auditoria
BEGIN
  FOR p IN (SELECT policy_name FROM audit_unified_policies
            WHERE policy_name LIKE 'POL\_CITARI\_%' ESCAPE '\' GROUP BY policy_name) LOOP
    FOR e IN (SELECT 1 FROM audit_unified_enabled_policies WHERE policy_name = p.policy_name FETCH FIRST 1 ROWS ONLY) LOOP
      EXECUTE IMMEDIATE 'NOAUDIT POLICY ' || p.policy_name;
    END LOOP;
    EXECUTE IMMEDIATE 'DROP AUDIT POLICY ' || p.policy_name;
    DBMS_OUTPUT.PUT_LINE('politica eliminada: ' || p.policy_name);
  END LOOP;
END;
/

-- 2) Grants de tablas y de AUDIT_VIEWER a los roles
BEGIN
  FOR g IN (SELECT DISTINCT grantee, table_name, privilege FROM dba_tab_privs
            WHERE owner = 'CITARI' AND grantee IN ('ROL_SUPERADMIN','ROL_DUENO_DOMINIO','ROL_AUDITOR')) LOOP
    EXECUTE IMMEDIATE 'REVOKE ' || g.privilege || ' ON citari.' || g.table_name || ' FROM ' || g.grantee;
  END LOOP;
  FOR g IN (SELECT 1 FROM dba_role_privs WHERE grantee = 'ROL_AUDITOR' AND granted_role = 'AUDIT_VIEWER') LOOP
    EXECUTE IMMEDIATE 'REVOKE audit_viewer FROM rol_auditor';
  END LOOP;
END;
/

-- 3) Usuarios, roles y perfiles
BEGIN
  FOR u IN (SELECT username FROM dba_users WHERE username IN ('USR_SUPERADMIN','USR_DUENO','USR_AUDITOR')) LOOP
    EXECUTE IMMEDIATE 'DROP USER ' || u.username || ' CASCADE';
    DBMS_OUTPUT.PUT_LINE('usuario eliminado: ' || u.username);
  END LOOP;
  FOR r IN (SELECT role FROM dba_roles WHERE role IN ('ROL_SUPERADMIN','ROL_DUENO_DOMINIO','ROL_AUDITOR')) LOOP
    EXECUTE IMMEDIATE 'DROP ROLE ' || r.role;
    DBMS_OUTPUT.PUT_LINE('rol eliminado: ' || r.role);
  END LOOP;
  FOR f IN (SELECT DISTINCT profile FROM dba_profiles WHERE profile IN ('PERFIL_ADMINISTRATIVO','PERFIL_OPERATIVO')) LOOP
    EXECUTE IMMEDIATE 'DROP PROFILE ' || f.profile;
    DBMS_OUTPUT.PUT_LINE('perfil eliminado: ' || f.profile);
  END LOOP;
END;
/
