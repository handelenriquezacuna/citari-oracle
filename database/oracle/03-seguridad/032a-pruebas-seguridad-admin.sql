-- Pruebas de seguridad ejecutadas como ADMIN: cifrado de ADB, bcrypt, TLS, perfil y contrasena debil (prueba 4 y 5).
-- Lo ejecuta ADMIN. Orden: tras P1 (requiere USR_AUDITOR y los perfiles) y 031-cifrado.sql.
-- Espera errores: WHENEVER SQLERROR CONTINUE. La prueba 5 usa un usuario desechable (USR_PRUEBA_P2): nunca toca
-- la contrasena de un usuario real, y borra el desechable si llegara a crearse.
SET DEFINE OFF
SET LINESIZE 200
SET SERVEROUTPUT ON
WHENEVER SQLERROR CONTINUE

PROMPT == Paso 1: cifrado en reposo de ADB (TDE)
SELECT tablespace_name, encrypted FROM dba_tablespaces ORDER BY 1;
SELECT ts#, encryptionalg, encryptedts FROM v$encrypted_tablespaces ORDER BY 1;

PROMPT == Paso 1: cifrado en transito (TLS) de esta sesion
SELECT SYS_CONTEXT('USERENV','NETWORK_PROTOCOL') AS protocolo, SYS_CONTEXT('USERENV','AUTHENTICATION_METHOD') AS autenticacion FROM dual;

PROMPT == Paso 2: contrasenas de la app (solo prefijo y longitud, no el hash)
SELECT 'superadmins' AS tabla, SUBSTR(contrasena_encriptada,1,4) AS prefijo, LENGTH(contrasena_encriptada) AS largo, COUNT(*) AS filas
  FROM citari.superadmins GROUP BY SUBSTR(contrasena_encriptada,1,4), LENGTH(contrasena_encriptada)
UNION ALL
SELECT 'duenos_de_dominios', SUBSTR(contrasena_encriptada,1,4), LENGTH(contrasena_encriptada), COUNT(*)
  FROM citari.duenos_de_dominios GROUP BY SUBSTR(contrasena_encriptada,1,4), LENGTH(contrasena_encriptada);

PROMPT == Esquema de la llave: sin login y sin acceso para los roles de P1
SELECT username, authentication_type FROM dba_users WHERE username = 'CITARI_SEC';
SELECT grantee, table_name, privilege FROM dba_tab_privs WHERE owner = 'CITARI_SEC' ORDER BY 1, 2;
SELECT grantee, table_name, privilege FROM dba_tab_privs
 WHERE grantee = 'ROL_AUDITOR' AND table_name IN ('PKG_CIFRADO','LLAVES','CLIENTES_DATOS_SENSIBLES','V_CLIENTES_SENSIBLES_DESCIFRADO');

PROMPT == Prueba 4 (cita del Avance 1): perfil con 3 intentos fallidos
SELECT profile, resource_name, limit FROM dba_profiles
 WHERE profile IN ('PERFIL_ADMINISTRATIVO','PERFIL_OPERATIVO') AND resource_name IN ('FAILED_LOGIN_ATTEMPTS','PASSWORD_LOCK_TIME') ORDER BY 1, 2;

PROMPT == Prueba 5a: contrasena corta con el perfil del proyecto (ADB aplica antes su perfil obligatorio: ORA-28219 o ORA-28003)
CREATE USER usr_prueba_p2 IDENTIFIED BY "debil" PROFILE perfil_administrativo;
PROMPT == Prueba 5b: 12 caracteres con mayuscula, minuscula y digito, sin caracter especial (esperado ORA-28003 de la funcion del perfil)
CREATE USER usr_prueba_p2 IDENTIFIED BY "Abcdefghij12" PROFILE perfil_administrativo;
PROMPT == Comprobacion: el usuario desechable no existe (0 filas) y los usuarios reales siguen abiertos
SELECT COUNT(*) AS usr_prueba_p2_existe FROM dba_users WHERE username = 'USR_PRUEBA_P2';
BEGIN
  FOR r IN (SELECT 1 FROM dba_users WHERE username = 'USR_PRUEBA_P2') LOOP
    EXECUTE IMMEDIATE 'DROP USER usr_prueba_p2';
    DBMS_OUTPUT.PUT_LINE('ATENCION: la contrasena debil fue aceptada; usuario desechable borrado.');
  END LOOP;
END;
/
SELECT username, profile, account_status FROM dba_users WHERE username LIKE 'USR\_%' ESCAPE '\' ORDER BY 1;
