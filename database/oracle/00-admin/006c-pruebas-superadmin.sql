-- Pruebas de permisos de USR_SUPERADMIN: lectura en tablas sensibles y escritura en un catalogo (revertida con ROLLBACK).
-- Se ejecuta como USR_SUPERADMIN (make adb-sql AS=USR_SUPERADMIN ...). Orden: despues de 001-005.
-- Los ORA- de este script serian un fallo de la prueba; nada queda grabado (ROLLBACK).
WHENEVER SQLERROR CONTINUE
SET ECHO ON
SELECT user AS conectado_como FROM dual;
SELECT role FROM session_roles ORDER BY role;
SELECT COUNT(*) AS filas_superadmins FROM citari.superadmins;
SELECT COUNT(*) AS filas_duenos FROM citari.duenos_de_dominios;
SELECT COUNT(*) AS filas_registros FROM citari.registros;
INSERT INTO citari.tipos_negocios (nombre) VALUES ('P1_PRUEBA_SUPERADMIN');
SELECT COUNT(*) AS visible_en_la_transaccion FROM citari.tipos_negocios WHERE nombre = 'P1_PRUEBA_SUPERADMIN';
ROLLBACK;
SELECT COUNT(*) AS tras_rollback FROM citari.tipos_negocios WHERE nombre = 'P1_PRUEBA_SUPERADMIN';
