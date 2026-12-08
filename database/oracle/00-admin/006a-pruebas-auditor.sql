-- Pruebas de permisos de USR_AUDITOR: lectura permitida, escritura y tablas con hash rechazadas, lectura de la pista.
-- Se ejecuta como USR_AUDITOR (make adb-sql AS=USR_AUDITOR ...). Orden: despues de 001-005.
-- Los ORA- de este script son el resultado esperado de la prueba (WHENEVER SQLERROR CONTINUE).
WHENEVER SQLERROR CONTINUE
SET ECHO ON
SELECT user AS conectado_como FROM dual;
SELECT role FROM session_roles ORDER BY role;
-- Permitido
SELECT COUNT(*) AS filas_clientes FROM citari.clientes;
SELECT COUNT(*) AS filas_registros FROM citari.registros;
-- Rechazado: escritura (23ai informa ORA-41900 'missing INSERT privilege'; es el equivalente especifico de ORA-01031)
INSERT INTO citari.tipos_negocios (nombre) VALUES ('P1_PRUEBA_AUDITOR');
UPDATE citari.clientes SET dominio_id = dominio_id WHERE ROWNUM = 1;
DELETE FROM citari.registros WHERE ROWNUM = 1;
-- Rechazado: DDL y GRANT sin privilegio de sistema (esperado ORA-01031)
CREATE TABLE citari.p1_no_debe_existir (id NUMBER);
GRANT SELECT ON citari.clientes TO usr_dueno;
-- Rechazado: tablas con hash de contrasena (esperado ORA-00942, el objeto no es visible)
SELECT COUNT(*) FROM citari.superadmins;
SELECT COUNT(*) FROM citari.duenos_de_dominios;
ROLLBACK;
-- Permitido por AUDIT_VIEWER: lectura de la pista
SELECT COUNT(*) AS eventos_en_pista FROM unified_audit_trail;
