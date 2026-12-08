-- Pruebas de permisos de USR_DUENO: escritura operativa permitida, catalogos solo lectura, sin acceso a superadmins/registros.
-- Se ejecuta como USR_DUENO (make adb-sql AS=USR_DUENO ...). Orden: despues de 001-005.
-- Los ORA- de este script son el resultado esperado de la prueba (WHENEVER SQLERROR CONTINUE); todo lo escrito se revierte.
WHENEVER SQLERROR CONTINUE
SET ECHO ON
SELECT user AS conectado_como FROM dual;
SELECT role FROM session_roles ORDER BY role;
-- Permitido
SELECT COUNT(*) AS filas_clientes FROM citari.clientes;
UPDATE citari.clientes SET dominio_id = dominio_id WHERE ROWNUM = 1;
ROLLBACK;
SELECT COUNT(*) AS filas_tipos_negocios FROM citari.tipos_negocios;
-- Rechazado: escribir en un catalogo (esperado ORA-01031)
INSERT INTO citari.tipos_negocios (nombre) VALUES ('P1_PRUEBA_DUENO');
-- Rechazado: sin acceso (esperado ORA-00942)
SELECT COUNT(*) FROM citari.superadmins;
SELECT COUNT(*) FROM citari.duenos_de_dominios;
SELECT COUNT(*) FROM citari.registros;
ROLLBACK;
