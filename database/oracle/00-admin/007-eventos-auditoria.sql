-- Genera eventos auditables (GRANT, REVOKE, DDL de tabla) y consulta la pista unificada filtrada por las politicas POL_CITARI_*.
-- Se ejecuta como ADMIN. Orden: despues de 001-005 y de las pruebas 006a-c.
-- Re-ejecutable: la tabla temporal se elimina si existe (ORA-00942 ignorado de forma explicita).
SET VERIFY OFF
SET SERVEROUTPUT ON
WHENEVER SQLERROR EXIT FAILURE

BEGIN
  BEGIN EXECUTE IMMEDIATE 'DROP TABLE p1_tmp_auditoria PURGE';
  EXCEPTION WHEN OTHERS THEN IF SQLCODE != -942 THEN RAISE; END IF; END;
END;
/
CREATE TABLE p1_tmp_auditoria (id NUMBER);
ALTER TABLE p1_tmp_auditoria ADD (detalle VARCHAR2(20));
DROP TABLE p1_tmp_auditoria PURGE;
GRANT SELECT ON citari.tipos_negocios TO rol_auditor;
REVOKE SELECT ON citari.tipos_negocios FROM rol_auditor;
GRANT SELECT ON citari.tipos_negocios TO rol_auditor;

SET PAGESIZE 200 LINESIZE 220
COLUMN event_timestamp FORMAT A28
COLUMN dbusername FORMAT A15
COLUMN action_name FORMAT A16
COLUMN object_name FORMAT A20
COLUMN unified_audit_policies FORMAT A28
COLUMN sql_text FORMAT A60
SELECT event_timestamp, dbusername, action_name, object_name, return_code, unified_audit_policies
FROM   unified_audit_trail
WHERE  unified_audit_policies LIKE '%POL_CITARI_%'
ORDER  BY event_timestamp DESC
FETCH FIRST 40 ROWS ONLY;
