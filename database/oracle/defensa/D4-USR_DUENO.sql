-- D4-USR_DUENO.sql: guion de la defensa con el dueño de dominio (P1: CRUD operativo, catálogos de solo
--   lectura y sin acceso a datos de la plataforma).
-- Conexión en SQL Developer: citari_USR_DUENO (usuario USR_DUENO, Cloud Wallet, citarioracle_tp).
-- Ejecutar con F5. Las escrituras de demostracion se revierten al SAVEPOINT.
-- Los ORA- marcados como esperados son la prueba.
SET PAGESIZE 200
SET LINESIZE 200
SET FEEDBACK ON
WHENEVER SQLERROR CONTINUE

SELECT USER AS usuario FROM dual;
SELECT role FROM session_roles ORDER BY role;

-- Las operaciones permitidas se revierten al savepoint.
SAVEPOINT DEFENSA_DUENO;
INSERT INTO citari.clientes (dominio_id, nombre, apellido_1)
VALUES (1, 'Cliente', 'Defensa');
UPDATE citari.servicios SET actualizado_en = actualizado_en WHERE servicio_id = 1;
ROLLBACK TO DEFENSA_DUENO;

SELECT COUNT(*) AS estados FROM citari.estados_reservaciones;
SAVEPOINT DEFENSA_CATALOGO;
INSERT INTO citari.estados_reservaciones (nombre) VALUES ('estado del dueno');
ROLLBACK TO DEFENSA_CATALOGO;

-- Estos accesos deben ser rechazados por falta de permisos.
SELECT COUNT(*) FROM citari.superadmins;
SELECT COUNT(*) FROM citari.duenos_de_dominios;
SELECT COUNT(*) FROM citari.registros;

-- La API aplica el filtro por negocio porque esta cuenta tecnica es compartida.
