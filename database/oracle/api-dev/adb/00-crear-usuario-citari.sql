-- 00-crear-usuario-citari.sql: crea el dueño del esquema de la app en Autonomous Database.
-- Se ejecuta como ADMIN (lo corre `make adb-init`). Idempotente: si CITARI ya existe,
-- no cambia su contraseña (evita ORA-28007 por reuso), solo asegura quota, desbloqueo y grants.
-- Requiere la variable de sustitución citari_pw (la define loader.sh, nunca va en el repo).
--
-- Nota: este es el usuario PROVISIONAL de la app (esquema api-dev). Perfiles, roles y
-- usuarios de rol del curso van en database/oracle/00-admin (tarea P1).
SET VERIFY OFF
SET FEEDBACK OFF
SET SERVEROUTPUT ON

DECLARE
  n NUMBER;
BEGIN
  SELECT COUNT(*) INTO n FROM dba_users WHERE username = 'CITARI';
  IF n = 0 THEN
    EXECUTE IMMEDIATE 'CREATE USER CITARI IDENTIFIED BY "&citari_pw" '
                   || 'DEFAULT TABLESPACE DATA QUOTA UNLIMITED ON DATA';
    DBMS_OUTPUT.PUT_LINE('[adb] usuario CITARI creado');
  ELSE
    EXECUTE IMMEDIATE 'ALTER USER CITARI QUOTA UNLIMITED ON DATA ACCOUNT UNLOCK';
    DBMS_OUTPUT.PUT_LINE('[adb] usuario CITARI ya existia: quota y desbloqueo asegurados');
  END IF;
END;
/

-- Privilegios mínimos para crear y ejecutar el esquema api-dev (tablas, vistas, PL/SQL, triggers).
GRANT CREATE SESSION, CREATE TABLE, CREATE VIEW, CREATE PROCEDURE, CREATE TRIGGER,
      CREATE SEQUENCE, CREATE TYPE, CREATE SYNONYM, CREATE MATERIALIZED VIEW TO CITARI;
-- 03-funciones.sql usa DBMS_CRYPTO (hash de códigos de rastreo); no es público por defecto.
GRANT EXECUTE ON SYS.DBMS_CRYPTO TO CITARI;

PROMPT [adb] grants de CITARI aplicados
