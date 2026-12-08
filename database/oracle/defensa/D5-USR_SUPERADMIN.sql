-- D5-USR_SUPERADMIN.sql: guion de la defensa con el administrador de la plataforma (P1: acceso total
--   a los datos de CITARI; P2: único rol que descifra y ve datos personales en claro).
-- Conexión en SQL Developer: citari_USR_SUPERADMIN (usuario USR_SUPERADMIN, Cloud Wallet, citarioracle_tp).
-- Ejecutar con F5. Las escrituras de demostracion se revierten al SAVEPOINT.
-- Perfil administrativo: 1 sesion simultanea.
SET PAGESIZE 200
SET LINESIZE 200
SET FEEDBACK ON
WHENEVER SQLERROR CONTINUE

SELECT USER AS usuario FROM dual;
SELECT role FROM session_roles ORDER BY role;

-- Acceso del administrador de Citari a los datos de la plataforma.
SELECT COUNT(*) AS superadmins FROM citari.superadmins;
SELECT COUNT(*) AS duenos FROM citari.duenos_de_dominios;

-- Esta escritura de prueba se revierte al savepoint.
SAVEPOINT DEFENSA_SUPERADMIN;
INSERT INTO citari.tipos_negocios (nombre) VALUES ('Tipo creado en la defensa');
ROLLBACK TO DEFENSA_SUPERADMIN;

-- El rol autorizado puede consultar datos descifrados.
SELECT * FROM citari.v_clientes_sensibles_descifrado ORDER BY 1 FETCH FIRST 5 ROWS ONLY;

SELECT cc.cliente_id, cc.correo, ct.telefono
  FROM citari.clientes_correos cc
  JOIN citari.clientes_telefonos ct ON ct.cliente_id = cc.cliente_id
 ORDER BY cc.cliente_id FETCH FIRST 5 ROWS ONLY;

-- Administrar datos de Citari no concede privilegios de DBA.
SELECT COUNT(*) AS privilegios_admin_cuentas
  FROM session_privs
 WHERE privilege IN ('CREATE USER', 'ALTER USER', 'DROP USER', 'CREATE ROLE', 'DROP ROLE');
