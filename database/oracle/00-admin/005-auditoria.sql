-- Crea y activa las politicas de auditoria unificada POL_CITARI_* y lista las politicas activas de ADB.
-- Se ejecuta como ADMIN. Orden: 5 de 5 (001 -> 005); 099 las desactiva y elimina.
-- Re-ejecutable: primero desactiva y elimina las POL_CITARI_* que existan, luego las recrea.
SET VERIFY OFF
WHENEVER SQLERROR EXIT FAILURE

-- Limpieza previa (misma logica en 099-teardown.sql).
BEGIN
  FOR p IN (SELECT policy_name FROM audit_unified_policies
            WHERE policy_name LIKE 'POL\_CITARI\_%' ESCAPE '\' GROUP BY policy_name) LOOP
    FOR e IN (SELECT 1 FROM audit_unified_enabled_policies WHERE policy_name = p.policy_name FETCH FIRST 1 ROWS ONLY) LOOP
      EXECUTE IMMEDIATE 'NOAUDIT POLICY ' || p.policy_name;
    END LOOP;
    EXECUTE IMMEDIATE 'DROP AUDIT POLICY ' || p.policy_name;
  END LOOP;
END;
/

-- 1) Inicios de sesion fallidos, de cualquier usuario (ADB ya trae ORA_LOGON_FAILURES; esta queda propia y explicita).
CREATE AUDIT POLICY pol_citari_logon_fallidos ACTIONS LOGON;
AUDIT POLICY pol_citari_logon_fallidos WHENEVER NOT SUCCESSFUL;

-- 2) Cambios de estructura de tablas (de cualquier usuario, para no perder el DDL emitido por ADMIN sobre citari.*).
CREATE AUDIT POLICY pol_citari_ddl_tablas ACTIONS CREATE TABLE, ALTER TABLE, DROP TABLE;
AUDIT POLICY pol_citari_ddl_tablas;

-- 3) Cambios de privilegios y de cuentas.
CREATE AUDIT POLICY pol_citari_privilegios
  ACTIONS GRANT, REVOKE, CREATE USER, ALTER USER, DROP USER, CREATE ROLE, DROP ROLE;
AUDIT POLICY pol_citari_privilegios;

-- 4) Acceso a las tablas sensibles. EXCEPT citari: la aplicacion las consulta en cada login/accion y inflaria la pista.
CREATE AUDIT POLICY pol_citari_acceso_sensible ACTIONS
  SELECT ON citari.superadmins,         INSERT ON citari.superadmins,
  UPDATE ON citari.superadmins,         DELETE ON citari.superadmins,
  SELECT ON citari.duenos_de_dominios,  INSERT ON citari.duenos_de_dominios,
  UPDATE ON citari.duenos_de_dominios,  DELETE ON citari.duenos_de_dominios,
  SELECT ON citari.registros,           INSERT ON citari.registros,
  UPDATE ON citari.registros,           DELETE ON citari.registros;
AUDIT POLICY pol_citari_acceso_sensible EXCEPT citari;

SET PAGESIZE 200 LINESIZE 200
COLUMN policy_name FORMAT A32
COLUMN enabled_option FORMAT A16
COLUMN entity_name FORMAT A20
SELECT policy_name, enabled_option, entity_name, success, failure
FROM   audit_unified_enabled_policies
WHERE  policy_name LIKE 'POL\_CITARI\_%' ESCAPE '\'
ORDER  BY policy_name;

-- Politicas que ADB ya trae activas (no creadas por este script).
SELECT policy_name, enabled_option, entity_name, success, failure
FROM   audit_unified_enabled_policies
WHERE  policy_name NOT LIKE 'POL\_CITARI\_%' ESCAPE '\'
ORDER  BY policy_name, entity_name;
