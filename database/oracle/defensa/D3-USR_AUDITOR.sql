-- D3-USR_AUDITOR.sql: guion de la defensa con el usuario de solo lectura (P1 mínimo privilegio, P2 redacción
--   y cifrado vistos desde un rol sin permiso).
-- Conexión en SQL Developer: citari_USR_AUDITOR (usuario USR_AUDITOR, Cloud Wallet, citarioracle_tp).
-- Ejecutar con F5. Los ORA- de este guion son ESPERADOS: demuestran que el acceso está restringido.
-- ¡Cuidado al crear la conexión! El perfil bloquea la cuenta al tercer intento fallido de contraseña.
SET PAGESIZE 200
SET LINESIZE 200
SET FEEDBACK OFF
WHENEVER SQLERROR CONTINUE

-- Identidad y permisos efectivos de la cuenta auditora.
SELECT USER AS usuario, SYS_CONTEXT('USERENV', 'SESSION_USER') AS sesion FROM dual;
SELECT role FROM session_roles ORDER BY role;

SELECT COUNT(*) AS reservaciones FROM citari.reservaciones;
SELECT COUNT(*) AS registros_de_actividad FROM citari.registros;

-- Control de acceso: estos intentos deben ser rechazados y no cambian datos.
SAVEPOINT DEFENSA_AUDITOR;
INSERT INTO citari.tipos_negocios (nombre) VALUES ('intento del auditor');
UPDATE citari.reservaciones SET nota_interna = 'cambio del auditor' WHERE reserva_id = 1;
SELECT COUNT(*) AS privilegios_de_creacion
  FROM session_privs
 WHERE privilege IN ('CREATE TABLE', 'CREATE USER', 'CREATE ROLE');
ROLLBACK TO DEFENSA_AUDITOR;

SELECT COUNT(*) FROM citari.superadmins;
SELECT COUNT(*) FROM citari.duenos_de_dominios;

-- Datos personales redactados y documentos cifrados fuera del alcance del auditor.
SELECT cc.cliente_id, cc.correo, ct.telefono
  FROM citari.clientes_correos cc
  JOIN citari.clientes_telefonos ct ON ct.cliente_id = cc.cliente_id
 ORDER BY cc.cliente_id FETCH FIRST 5 ROWS ONLY;

SELECT * FROM citari.v_clientes_sensibles_descifrado FETCH FIRST 1 ROWS ONLY;
SELECT citari_sec.pkg_cifrado.descifrar(HEXTORAW('00')) FROM dual;

-- Confirmar en la auditoria los accesos permitidos y rechazados.
SELECT TO_CHAR(event_timestamp, 'YYYY-MM-DD HH24:MI:SS') AS cuando, dbusername AS usuario, action_name AS accion,
       object_name AS objeto, return_code AS codigo
  FROM unified_audit_trail
 WHERE event_timestamp > SYSTIMESTAMP - INTERVAL '1' DAY
   AND dbusername LIKE 'USR\_%' ESCAPE '\'
 ORDER BY event_timestamp DESC
 FETCH FIRST 15 ROWS ONLY;
