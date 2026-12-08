-- =====================================================================================================
-- P2-COMPLETO.sql  -  Seguridad y cifrado de Citari (Persona 2), todo en un solo archivo.
-- Base: Autonomous Database PROYECTOUFI (Oracle 19c), esquema CITARI.
-- Ejecucion: SQL Developer, conexion ADMIN con el wallet, abrir este archivo y F5 (Run Script).
--   Desde SQLcl: sql -cloudconfig Wallet_PROYECTOUFI.zip ADMIN@proyectoufi_low @P2-COMPLETO.sql
-- Re-ejecutable: la llave se genera una sola vez, los documentos solo se insertan si faltan y las
-- politicas de redaccion se recrean. No cambia contrasenas de usuarios reales.
-- Generado a partir de los scripts sueltos de esta carpeta (mismo codigo).
--
--   Parte 1  031  Esquema CITARI_SEC sin login, llave AES-256 y paquete PKG_CIFRADO
--   Parte 2  031b Tabla CLIENTES_DATOS_SENSIBLES cifrada y vista de descifrado (en CITARI)
--   Parte 3  031c Grants solo a ROL_SUPERADMIN
--   Parte 4  033  Data Redaction de correo y telefono para ROL_AUDITOR
--   Parte 5  032a Pruebas como ADMIN (TDE, TLS, bcrypt, llave aislada, contrasena debil)
--   Apendice      Pruebas con otra conexion: 032b (CITARI), 032c (USR_AUDITOR), 032d (USR_SUPERADMIN)
-- =====================================================================================================
SET DEFINE OFF
SET SERVEROUTPUT ON
SET LINESIZE 200

-- =====================================================================================================
-- Parte 1: 031-cifrado.sql
-- =====================================================================================================
-- Crea el esquema CITARI_SEC (sin login), la llave AES-256 y el paquete PKG_CIFRADO.
-- Lo ejecuta ADMIN. Orden: 1 de 3 (luego 031b-cifrado-citari.sql como CITARI y 031c-grants-roles.sql como ADMIN).
-- Re-ejecutable: la llave se genera una sola vez (DBMS_CRYPTO.RANDOMBYTES) y nunca aparece en el script.
SET DEFINE OFF
SET SERVEROUTPUT ON
WHENEVER SQLERROR EXIT FAILURE

DECLARE
  v_n NUMBER;
BEGIN
  SELECT COUNT(*) INTO v_n FROM dba_users WHERE username = 'CITARI_SEC';
  IF v_n = 0 THEN
    -- NO AUTHENTICATION: el esquema no tiene contrasena ni puede iniciar sesion.
    EXECUTE IMMEDIATE 'CREATE USER citari_sec NO AUTHENTICATION QUOTA 5M ON data';
  END IF;
  EXECUTE IMMEDIATE 'GRANT CREATE TABLE, CREATE PROCEDURE TO citari_sec';
  EXECUTE IMMEDIATE 'GRANT EXECUTE ON sys.dbms_crypto TO citari_sec';
END;
/

DECLARE
  PROCEDURE ejecutar_ignorando(p_sql VARCHAR2, p_codigo NUMBER) IS
  BEGIN
    EXECUTE IMMEDIATE p_sql;
  EXCEPTION WHEN OTHERS THEN
    IF SQLCODE != p_codigo THEN RAISE; END IF;
  END;
BEGIN
  -- -955: la tabla ya existe
  ejecutar_ignorando('CREATE TABLE citari_sec.llaves (
      llave_id  NUMBER(3) NOT NULL,
      llave     RAW(32)   NOT NULL,
      creada_en TIMESTAMP DEFAULT SYS_EXTRACT_UTC(SYSTIMESTAMP) NOT NULL,
      CONSTRAINT pk_llaves PRIMARY KEY (llave_id))', -955);
END;
/

-- Genera la llave de 256 bits solo si no existe (aleatoria, nunca escrita en el script).
DECLARE
  v_n NUMBER;
BEGIN
  SELECT COUNT(*) INTO v_n FROM citari_sec.llaves WHERE llave_id = 1;
  IF v_n = 0 THEN
    INSERT INTO citari_sec.llaves (llave_id, llave) VALUES (1, DBMS_CRYPTO.RANDOMBYTES(32));
    COMMIT;
  END IF;
END;
/

CREATE OR REPLACE PACKAGE citari_sec.pkg_cifrado AUTHID DEFINER AS
  FUNCTION cifrar    (p_texto  IN VARCHAR2) RETURN RAW;
  FUNCTION descifrar (p_cifrado IN RAW)     RETURN VARCHAR2;
END pkg_cifrado;
/

CREATE OR REPLACE PACKAGE BODY citari_sec.pkg_cifrado AS
  -- AES-256, CBC, relleno PKCS5. Formato de salida: IV (16 bytes) || texto cifrado.
  c_modo CONSTANT PLS_INTEGER := DBMS_CRYPTO.ENCRYPT_AES256 + DBMS_CRYPTO.CHAIN_CBC + DBMS_CRYPTO.PAD_PKCS5;

  FUNCTION llave RETURN RAW IS
    v_llave RAW(32);
  BEGIN
    SELECT llave INTO v_llave FROM citari_sec.llaves WHERE llave_id = 1;
    RETURN v_llave;
  END llave;

  FUNCTION cifrar (p_texto IN VARCHAR2) RETURN RAW IS
    v_iv RAW(16) := DBMS_CRYPTO.RANDOMBYTES(16);
  BEGIN
    IF p_texto IS NULL THEN RETURN NULL; END IF;
    RETURN UTL_RAW.CONCAT(v_iv,
             DBMS_CRYPTO.ENCRYPT(UTL_I18N.STRING_TO_RAW(p_texto, 'AL32UTF8'), c_modo, llave, v_iv));
  END cifrar;

  FUNCTION descifrar (p_cifrado IN RAW) RETURN VARCHAR2 IS
    v_iv RAW(16);
  BEGIN
    IF p_cifrado IS NULL THEN RETURN NULL; END IF;
    v_iv := UTL_RAW.SUBSTR(p_cifrado, 1, 16);
    RETURN UTL_I18N.RAW_TO_CHAR(
             DBMS_CRYPTO.DECRYPT(UTL_RAW.SUBSTR(p_cifrado, 17), c_modo, llave, v_iv), 'AL32UTF8');
  END descifrar;
END pkg_cifrado;
/

-- Solo CITARI (la app) puede ejecutar el paquete desde aqui; los roles se otorgan en 031c.
GRANT EXECUTE ON citari_sec.pkg_cifrado TO citari;

SELECT object_name, object_type, status FROM dba_objects WHERE owner = 'CITARI_SEC' ORDER BY 2, 1;
SELECT username, account_status, authentication_type FROM dba_users WHERE username = 'CITARI_SEC';
SELECT COUNT(*) AS llaves_registradas, MAX(LENGTH(llave)/2) AS bytes_de_llave FROM citari_sec.llaves;

-- =====================================================================================================
-- Parte 2: 031b-cifrado-citari.sql
-- =====================================================================================================
-- Crea CITARI.CLIENTES_DATOS_SENSIBLES (documento de identidad cifrado) y la vista de descifrado.
-- Lo ejecuta CITARI o ADMIN (fija CURRENT_SCHEMA = CITARI: los objetos quedan en CITARI). Orden: 2 de 3 (despues de 031-cifrado.sql; antes de 031c-grants-roles.sql).
-- Re-ejecutable: solo inserta los clientes que aun no tienen fila. Documentos ficticios.
SET DEFINE OFF
WHENEVER SQLERROR EXIT FAILURE

ALTER SESSION SET CURRENT_SCHEMA = citari;

DECLARE
  v_n NUMBER;
BEGIN
  SELECT COUNT(*) INTO v_n FROM all_tables WHERE owner = 'CITARI' AND table_name = 'CLIENTES_DATOS_SENSIBLES';
  IF v_n = 0 THEN
    EXECUTE IMMEDIATE 'CREATE TABLE clientes_datos_sensibles (
        cliente_id                 NUMBER(10) NOT NULL,
        documento_identidad_cifrado RAW(128)  NOT NULL,
        creado_en                  TIMESTAMP DEFAULT SYS_EXTRACT_UTC(SYSTIMESTAMP) NOT NULL,
        CONSTRAINT pk_clientes_datos_sensibles PRIMARY KEY (cliente_id),
        CONSTRAINT fk_cds_cliente_id FOREIGN KEY (cliente_id) REFERENCES clientes(cliente_id))';
  END IF;
END;
/

-- Documento ficticio determinista por cliente (p. ej. ID-000000123), cifrado con IV aleatorio.
INSERT INTO clientes_datos_sensibles (cliente_id, documento_identidad_cifrado)
SELECT c.cliente_id, citari_sec.pkg_cifrado.cifrar('ID-' || LPAD(c.cliente_id, 9, '0'))
  FROM clientes c
 WHERE NOT EXISTS (SELECT 1 FROM clientes_datos_sensibles s WHERE s.cliente_id = c.cliente_id);
COMMIT;

-- Envoltorio propio de CITARI: la vista no llama directo al paquete de CITARI_SEC. Asi solo el dueno de la
-- vista necesita EXECUTE sobre CITARI_SEC.PKG_CIFRADO y al usuario final le basta el SELECT de la vista,
-- tanto en 19c como en 23ai/26ai (donde la llamada directa exige privilegio al usuario final, ORA-41900).
CREATE OR REPLACE FUNCTION fn_descifrar_sensible (p_cifrado IN RAW) RETURN VARCHAR2
  AUTHID DEFINER AS
BEGIN
  RETURN citari_sec.pkg_cifrado.descifrar(p_cifrado);
END fn_descifrar_sensible;
/

-- Vista con el dato descifrado; el SELECT se otorga solo a ROL_SUPERADMIN (031c).
CREATE OR REPLACE VIEW v_clientes_sensibles_descifrado AS
SELECT cliente_id,
       fn_descifrar_sensible(documento_identidad_cifrado) AS documento_identidad,
       creado_en
  FROM clientes_datos_sensibles;

SELECT COUNT(*) AS filas_cifradas FROM clientes_datos_sensibles;

-- Vuelve al esquema de ADMIN para las partes siguientes.
ALTER SESSION SET CURRENT_SCHEMA = admin;

-- =====================================================================================================
-- Parte 3: 031c-grants-roles.sql
-- =====================================================================================================
-- Otorga EXECUTE del paquete y SELECT de la vista descifrada a ROL_SUPERADMIN (nunca a ROL_AUDITOR).
-- Lo ejecuta ADMIN. Orden: 3 de 3; re-ejecutar cuando P1 haya creado los roles (si no existen, avisa y sigue).
-- Re-ejecutable: los GRANT son idempotentes.
SET DEFINE OFF
SET SERVEROUTPUT ON
WHENEVER SQLERROR EXIT FAILURE

DECLARE
  v_n NUMBER;
BEGIN
  SELECT COUNT(*) INTO v_n FROM dba_roles WHERE role = 'ROL_SUPERADMIN';
  IF v_n = 0 THEN
    DBMS_OUTPUT.PUT_LINE('PENDIENTE: ROL_SUPERADMIN no existe aun; re-ejecutar este script despues de P1.');
  ELSE
    EXECUTE IMMEDIATE 'GRANT EXECUTE ON citari_sec.pkg_cifrado TO rol_superadmin';
    EXECUTE IMMEDIATE 'GRANT SELECT ON citari.v_clientes_sensibles_descifrado TO rol_superadmin';
    DBMS_OUTPUT.PUT_LINE('OK: grants otorgados a ROL_SUPERADMIN.');
  END IF;
END;
/

SELECT grantee, table_name, privilege FROM dba_tab_privs
 WHERE (owner = 'CITARI_SEC') OR (owner = 'CITARI' AND table_name IN ('V_CLIENTES_SENSIBLES_DESCIFRADO','CLIENTES_DATOS_SENSIBLES'))
 ORDER BY table_name, grantee;

-- =====================================================================================================
-- Parte 4: 033-redaccion.sql
-- =====================================================================================================
-- Data Redaction: ROL_AUDITOR ve parcial el correo y el telefono de clientes; CITARI y ROL_SUPERADMIN en claro.
-- Lo ejecuta ADMIN. Orden: independiente de 031 (puede ejecutarse antes o despues de crear ROL_AUDITOR).
-- Re-ejecutable: elimina la politica si existe y la vuelve a crear.
SET DEFINE OFF
SET SERVEROUTPUT ON
WHENEVER SQLERROR EXIT FAILURE

DECLARE
  PROCEDURE quitar(p_tabla VARCHAR2) IS
  BEGIN
    DBMS_REDACT.DROP_POLICY(object_schema => 'CITARI', object_name => p_tabla, policy_name => 'RED_' || p_tabla);
  EXCEPTION WHEN OTHERS THEN
    IF SQLCODE NOT IN (-28068, -28067, -28064) THEN RAISE; END IF;  -- no existe la politica
  END;
BEGIN
  quitar('CLIENTES_CORREOS');
  quitar('CLIENTES_TELEFONOS');

  DBMS_REDACT.ADD_POLICY(
    object_schema => 'CITARI', object_name => 'CLIENTES_CORREOS', column_name => 'CORREO',
    policy_name => 'RED_CLIENTES_CORREOS',
    function_type => DBMS_REDACT.REGEXP,
    regexp_pattern => DBMS_REDACT.RE_PATTERN_EMAIL_ADDRESS,
    regexp_replace_string => DBMS_REDACT.RE_REDACT_EMAIL_NAME,
    expression => 'SYS_CONTEXT(''SYS_SESSION_ROLES'',''ROL_AUDITOR'') = ''TRUE''');

  -- Telefono: se conservan los ultimos 4 caracteres.
  DBMS_REDACT.ADD_POLICY(
    object_schema => 'CITARI', object_name => 'CLIENTES_TELEFONOS', column_name => 'TELEFONO',
    policy_name => 'RED_CLIENTES_TELEFONOS',
    function_type => DBMS_REDACT.REGEXP,
    regexp_pattern => '^.*(.{4})$',
    regexp_replace_string => '****\1',
    expression => 'SYS_CONTEXT(''SYS_SESSION_ROLES'',''ROL_AUDITOR'') = ''TRUE''');
END;
/

SELECT object_name, column_name, function_type FROM redaction_columns ORDER BY 1;
SELECT object_name, policy_name, enable, expression FROM redaction_policies ORDER BY 1;

-- =====================================================================================================
-- Parte 5: 032a-pruebas-seguridad-admin.sql
-- =====================================================================================================
-- Pruebas de seguridad ejecutadas como ADMIN: cifrado de ADB, bcrypt, TLS, perfil y contrasena debil (prueba 4 y 5).
-- Lo ejecuta ADMIN. Orden: tras P1 (requiere USR_AUDITOR y los perfiles) y 031-cifrado.sql.
-- Espera errores: WHENEVER SQLERROR CONTINUE. La prueba 5 usa un usuario desechable (USR_PRUEBA_P2): nunca toca
-- la contrasena de un usuario real, y borra el desechable si llegara a crearse.
SET DEFINE OFF
SET LINESIZE 200
SET SERVEROUTPUT ON
WHENEVER SQLERROR CONTINUE

-- Paso 1: cifrado en reposo de ADB (TDE)
SELECT tablespace_name, encrypted FROM dba_tablespaces ORDER BY 1;
SELECT ts#, encryptionalg, encryptedts FROM v$encrypted_tablespaces ORDER BY 1;

-- Paso 1: cifrado en transito (TLS) de esta sesion
SELECT SYS_CONTEXT('USERENV','NETWORK_PROTOCOL') AS protocolo, SYS_CONTEXT('USERENV','AUTHENTICATION_METHOD') AS autenticacion FROM dual;

-- Paso 2: contrasenas de la app (solo prefijo y longitud, no el hash)
SELECT 'superadmins' AS tabla, SUBSTR(contrasena_encriptada,1,4) AS prefijo, LENGTH(contrasena_encriptada) AS largo, COUNT(*) AS filas
  FROM citari.superadmins GROUP BY SUBSTR(contrasena_encriptada,1,4), LENGTH(contrasena_encriptada)
UNION ALL
SELECT 'duenos_de_dominios', SUBSTR(contrasena_encriptada,1,4), LENGTH(contrasena_encriptada), COUNT(*)
  FROM citari.duenos_de_dominios GROUP BY SUBSTR(contrasena_encriptada,1,4), LENGTH(contrasena_encriptada);

-- Esquema de la llave: sin login y sin acceso para los roles de P1
SELECT username, authentication_type FROM dba_users WHERE username = 'CITARI_SEC';
SELECT grantee, table_name, privilege FROM dba_tab_privs WHERE owner = 'CITARI_SEC' ORDER BY 1, 2;
SELECT grantee, table_name, privilege FROM dba_tab_privs
 WHERE grantee = 'ROL_AUDITOR' AND table_name IN ('PKG_CIFRADO','LLAVES','CLIENTES_DATOS_SENSIBLES','V_CLIENTES_SENSIBLES_DESCIFRADO');

-- Prueba 4 (cita del Avance 1): perfil con 3 intentos fallidos
SELECT profile, resource_name, limit FROM dba_profiles
 WHERE profile IN ('PERFIL_ADMINISTRATIVO','PERFIL_OPERATIVO') AND resource_name IN ('FAILED_LOGIN_ATTEMPTS','PASSWORD_LOCK_TIME') ORDER BY 1, 2;

-- Prueba 5a: contrasena corta con el perfil del proyecto (ADB aplica antes su perfil obligatorio: ORA-28219 o ORA-28003)
CREATE USER usr_prueba_p2 IDENTIFIED BY "debil" PROFILE perfil_administrativo;
-- Prueba 5b: 12 caracteres con mayuscula, minuscula y digito, sin caracter especial (esperado ORA-28003 de la funcion del perfil)
CREATE USER usr_prueba_p2 IDENTIFIED BY "Abcdefghij12" PROFILE perfil_administrativo;
-- Comprobacion: el usuario desechable no existe (0 filas) y los usuarios reales siguen abiertos
SELECT COUNT(*) AS usr_prueba_p2_existe FROM dba_users WHERE username = 'USR_PRUEBA_P2';
BEGIN
  FOR r IN (SELECT 1 FROM dba_users WHERE username = 'USR_PRUEBA_P2') LOOP
    EXECUTE IMMEDIATE 'DROP USER usr_prueba_p2';
    DBMS_OUTPUT.PUT_LINE('ATENCION: la contrasena debil fue aceptada; usuario desechable borrado.');
  END LOOP;
END;
/
SELECT username, profile, account_status FROM dba_users WHERE username LIKE 'USR\_%' ESCAPE '\' ORDER BY 1;

-- Fin de la parte ADMIN. El apendice esta comentado: copiarlo en la conexion indicada o abrir el archivo suelto.

-- =====================================================================================================
-- Apendice: 032b-pruebas-seguridad-citari.sql  ->  conexion CITARI
-- =====================================================================================================
-- -- Pruebas de seguridad como CITARI (la app): SELECT ilegible, descifrado, redaccion transparente e inyeccion SQL (pruebas 1, 2 y 7).
-- -- Lo ejecuta CITARI (o ADMIN[CITARI] por proxy, ver 030). Orden: tras 031b y 033. Solo lecturas.
-- -- Espera errores: WHENEVER SQLERROR CONTINUE.
-- SET DEFINE OFF
-- SET LINESIZE 200
-- SET SERVEROUTPUT ON
-- COLUMN documento_identidad_cifrado FORMAT A64
-- WHENEVER SQLERROR CONTINUE
-- 
-- -- Prueba 1: SELECT directo sobre la columna cifrada (ilegible)
-- SELECT cliente_id, documento_identidad_cifrado FROM clientes_datos_sensibles ORDER BY cliente_id FETCH FIRST 3 ROWS ONLY;
-- SELECT cliente_id, UTL_RAW.CAST_TO_VARCHAR2(UTL_RAW.SUBSTR(documento_identidad_cifrado, 17)) AS como_texto
--   FROM clientes_datos_sensibles ORDER BY cliente_id FETCH FIRST 2 ROWS ONLY;
-- 
-- -- Prueba 2: descifrar con la funcion correcta devuelve el original (ID-<cliente_id con 9 digitos>)
-- SELECT cliente_id, citari_sec.pkg_cifrado.descifrar(documento_identidad_cifrado) AS documento
--   FROM clientes_datos_sensibles ORDER BY cliente_id FETCH FIRST 3 ROWS ONLY;
-- SELECT COUNT(*) AS total,
--        SUM(CASE WHEN citari_sec.pkg_cifrado.descifrar(documento_identidad_cifrado) = 'ID-' || LPAD(cliente_id, 9, '0') THEN 1 ELSE 0 END) AS coinciden
--   FROM clientes_datos_sensibles;
-- -- Ida y vuelta con tildes y IV aleatorio (dos cifrados del mismo texto difieren)
-- SELECT citari_sec.pkg_cifrado.descifrar(citari_sec.pkg_cifrado.cifrar('Peña 123')) AS ida_y_vuelta,
--        CASE WHEN citari_sec.pkg_cifrado.cifrar('x') <> citari_sec.pkg_cifrado.cifrar('x') THEN 'IV distinto' ELSE 'IV igual' END AS iv
--   FROM dual;
-- 
-- -- La app ve correo y telefono en claro (redaccion no aplica a CITARI)
-- SELECT correo FROM clientes_correos ORDER BY cliente_correo_id FETCH FIRST 2 ROWS ONLY;
-- SELECT telefono FROM clientes_telefonos ORDER BY cliente_telefono_id FETCH FIRST 2 ROWS ONLY;
-- 
-- -- CITARI no puede leer la llave directamente
-- SELECT COUNT(*) FROM citari_sec.llaves;
-- 
-- -- Prueba 7a: la misma entrada maliciosa, concatenada (vulnerable) frente a variable de enlace (segura)
-- DECLARE
--   v_malo        VARCHAR2(100) := q'[x' OR '1'='1]';
--   v_concatenado NUMBER;
--   v_enlazado    NUMBER;
--   v_total       NUMBER;
-- BEGIN
--   SELECT COUNT(*) INTO v_total FROM clientes_correos;
--   -- Antipatron: la entrada se pega al texto SQL y cambia la logica del WHERE.
--   EXECUTE IMMEDIATE 'SELECT COUNT(*) FROM clientes_correos WHERE correo = ''' || v_malo || ''''
--     INTO v_concatenado;
--   -- Patron usado por el proyecto: variable de enlace, la entrada es solo un valor.
--   EXECUTE IMMEDIATE 'SELECT COUNT(*) FROM clientes_correos WHERE correo = :correo'
--     INTO v_enlazado USING v_malo;
--   DBMS_OUTPUT.PUT_LINE('total de correos            = ' || v_total);
--   DBMS_OUTPUT.PUT_LINE('concatenado (inyectado)     = ' || v_concatenado || '  <- devuelve todas las filas');
--   DBMS_OUTPUT.PUT_LINE('variable de enlace (segura) = ' || v_enlazado || '  <- busca el texto literal');
-- END;
-- /
-- 
-- -- Prueba 7b: SQL estatico de PL/SQL con texto de DROP TABLE como valor: se busca literal, no se ejecuta
-- DECLARE
--   v_malo VARCHAR2(100) := q'[Robert'); DROP TABLE clientes;--]';
--   v_n    NUMBER;
-- BEGIN
--   SELECT COUNT(*) INTO v_n FROM clientes WHERE apellido_1 = v_malo;
--   DBMS_OUTPUT.PUT_LINE('coincidencias con el texto malicioso = ' || v_n);
-- END;
-- /
-- 
-- -- Prueba 7c: texto malicioso donde se espera un NUMBER se rechaza por tipo (ORA-01722)
-- SELECT COUNT(*) FROM clientes WHERE cliente_id = TO_NUMBER('1 OR 1=1; DROP TABLE clientes');
-- -- La tabla clientes sigue intacta
-- SELECT COUNT(*) AS clientes FROM clientes;

-- =====================================================================================================
-- Apendice: 032c-pruebas-seguridad-auditor.sql  ->  conexion USR_AUDITOR
-- =====================================================================================================
-- -- Pruebas de seguridad como USR_AUDITOR: no descifra, ve redactado, ORA-01031 al escribir (pruebas 3 y 6).
-- -- Lo ejecuta USR_AUDITOR (o ADMIN[USR_AUDITOR] por proxy, ver 030). Orden: tras P1 (grants), 031c y 033.
-- -- Espera errores: WHENEVER SQLERROR CONTINUE.
-- SET DEFINE OFF
-- SET LINESIZE 200
-- WHENEVER SQLERROR CONTINUE
-- 
-- SELECT USER AS usuario FROM dual;
-- 
-- -- Prueba 3a: el auditor ve correo y telefono redactados (parcial)
-- SELECT correo FROM citari.clientes_correos ORDER BY cliente_correo_id FETCH FIRST 3 ROWS ONLY;
-- SELECT telefono FROM citari.clientes_telefonos ORDER BY cliente_telefono_id FETCH FIRST 3 ROWS ONLY;
-- 
-- -- Prueba 3b: no puede leer el dato cifrado ni la vista descifrada ni la llave
-- SELECT * FROM citari.clientes_datos_sensibles FETCH FIRST 1 ROWS ONLY;
-- SELECT * FROM citari.v_clientes_sensibles_descifrado FETCH FIRST 1 ROWS ONLY;
-- SELECT * FROM citari_sec.llaves;
-- 
-- -- Prueba 3c: no puede ejecutar el paquete de descifrado
-- SELECT citari_sec.pkg_cifrado.descifrar('00') FROM dual;
-- 
-- -- Prueba 6a: privilegio de sistema que no tiene (esperado ORA-01031)
-- CREATE TABLE prueba_sin_permiso (a NUMBER);
-- CREATE USER usuario_no_autorizado NO AUTHENTICATION;
-- -- Prueba 6b: escribir con solo SELECT sobre la tabla (esperado ORA-01031 en 19c; 23ai/26ai lo informa como ORA-41900)
-- UPDATE citari.clientes SET nombre = 'x' WHERE cliente_id = 1;
-- DELETE FROM citari.clientes_correos WHERE cliente_id = 1;
-- INSERT INTO citari.dominios (nombre) VALUES ('x');
-- ROLLBACK;

-- =====================================================================================================
-- Apendice: 032d-pruebas-seguridad-superadmin.sql  ->  conexion USR_SUPERADMIN
-- =====================================================================================================
-- -- Prueba complementaria como USR_SUPERADMIN: descifra por la vista y ve correo/telefono en claro.
-- -- Lo ejecuta USR_SUPERADMIN (o ADMIN[USR_SUPERADMIN] por proxy, ver 030). Orden: tras 031c y 033.
-- -- Espera errores: WHENEVER SQLERROR CONTINUE.
-- SET DEFINE OFF
-- SET LINESIZE 200
-- WHENEVER SQLERROR CONTINUE
-- 
-- SELECT USER AS usuario FROM dual;
-- -- Descifra por la vista (el SELECT de la vista basta)
-- SELECT cliente_id, documento_identidad FROM citari.v_clientes_sensibles_descifrado ORDER BY cliente_id FETCH FIRST 3 ROWS ONLY;
-- -- Sin SELECT sobre la tabla cifrada (esperado ORA-00942: minimo privilegio)
-- SELECT citari_sec.pkg_cifrado.descifrar(documento_identidad_cifrado) AS documento FROM citari.clientes_datos_sensibles FETCH FIRST 1 ROWS ONLY;
-- -- Correo y telefono en claro para el superadmin
-- SELECT correo FROM citari.clientes_correos ORDER BY cliente_correo_id FETCH FIRST 3 ROWS ONLY;
-- SELECT telefono FROM citari.clientes_telefonos ORDER BY cliente_telefono_id FETCH FIRST 3 ROWS ONLY;
-- -- Ni el superadmin lee la llave (esperado ORA-00942)
-- SELECT * FROM citari_sec.llaves;
