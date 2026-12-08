-- =====================================================================================================
-- P2-HISTORIA.sql  -  La historia de la seguridad de Citari, para la defensa (Persona 2, 3 a 5 minutos).
-- Base: PROYECTOUFI. Requiere haber ejecutado antes 03-seguridad/P2-COMPLETO.sql.
-- Como usarlo en SQL Developer: tres pestanas de conexion.
--   PARTE A  -> conexion ADMIN           (F5 sobre la parte A, o seleccionar y F5)
--   PARTE B  -> conexion USR_AUDITOR     (copiar la parte B en su hoja)
--   PARTE C  -> conexion USR_SUPERADMIN  (copiar la parte C en su hoja)
-- PERFIL_ADMINISTRATIVO permite 1 sesion por usuario: nadie mas debe estar conectado con esos usuarios.
-- Solo lecturas: no cambia datos ni contrasenas. Los errores son parte de la demostracion.
-- =====================================================================================================
SET DEFINE OFF
SET SERVEROUTPUT ON
SET LINESIZE 200
SET FEEDBACK OFF
COLUMN documento_identidad_cifrado FORMAT A70
WHENEVER SQLERROR CONTINUE

-- =====================================================================================================
-- PARTE A  -  conexion ADMIN
-- =====================================================================================================

-- ACTO 1. El problema
-- Citari guarda datos de clientes de muchos negocios: correos, telefonos y ahora su documento de identidad.
-- Pregunta: si alguien tiene permiso de lectura, que ve? Si alguien se roba una copia, que obtiene?

-- ACTO 2. Lo que Autonomous Database ya protege
-- En reposo: todos los tablespaces con datos estan cifrados con AES-256 (TDE).
SELECT tablespace_name, encrypted FROM dba_tablespaces ORDER BY 1;
-- En transito: esta sesion viaja por TCPS (TLS) gracias al wallet.
SELECT SYS_CONTEXT('USERENV','NETWORK_PROTOCOL') AS protocolo FROM dual;
-- Contrasenas de la aplicacion: hash bcrypt ($2b$, 60 caracteres), nunca texto ni cifrado reversible.
SELECT SUBSTR(contrasena_encriptada,1,4) AS prefijo, LENGTH(contrasena_encriptada) AS largo, COUNT(*) AS filas
  FROM citari.superadmins GROUP BY SUBSTR(contrasena_encriptada,1,4), LENGTH(contrasena_encriptada);
-- Limite: TDE no protege de quien tiene SELECT; la base le descifra todo. Por eso agregamos dos capas propias.

-- ACTO 3. Primera capa: cifrado de columna con DBMS_CRYPTO (AES-256, CBC, IV aleatorio)
-- El documento de identidad se guarda como RAW cifrado. Asi se ve en la tabla:
SELECT cliente_id, documento_identidad_cifrado FROM citari.clientes_datos_sensibles ORDER BY cliente_id FETCH FIRST 3 ROWS ONLY;
-- Convertido a texto sigue siendo basura:
SELECT cliente_id, UTL_RAW.CAST_TO_VARCHAR2(UTL_RAW.SUBSTR(documento_identidad_cifrado, 17)) AS como_texto
  FROM citari.clientes_datos_sensibles ORDER BY cliente_id FETCH FIRST 2 ROWS ONLY;
-- Cifrar dos veces el mismo texto da resultados distintos: el IV es aleatorio, no se filtran igualdades.
SELECT CASE WHEN citari_sec.pkg_cifrado.cifrar('x') <> citari_sec.pkg_cifrado.cifrar('x')
            THEN 'IV distinto en cada cifrado' ELSE 'IV igual' END AS iv FROM dual;
-- Con la funcion correcta se recupera el original. Cuantos de los documentos se descifran bien:
SELECT COUNT(*) AS total,
       SUM(CASE WHEN citari_sec.pkg_cifrado.descifrar(documento_identidad_cifrado) = 'ID-' || LPAD(cliente_id, 9, '0')
                THEN 1 ELSE 0 END) AS coinciden
  FROM citari.clientes_datos_sensibles;
-- Por que no ciframos el correo ni el telefono: el login busca por correo y tiene indice;
-- con IV aleatorio esa busqueda se rompe. Para ellos usamos la segunda capa (acto 6 y parte B).

-- ACTO 4. Donde vive la llave
-- La llave de 256 bits se genero dentro de la base (RANDOMBYTES) y nunca aparece en un script.
-- Vive en CITARI_SEC, un esquema sin contrasena ni login (NO AUTHENTICATION), separado de los datos.
SELECT username, authentication_type FROM dba_users WHERE username = 'CITARI_SEC';
SELECT COUNT(*) AS llaves, MAX(LENGTH(llave)/2) AS bytes FROM citari_sec.llaves;
-- Quien puede usar el paquete de cifrado: solo CITARI (la app) y ROL_SUPERADMIN. El auditor, nadie.
SELECT grantee, table_name, privilege FROM dba_tab_privs
 WHERE owner = 'CITARI_SEC' OR (owner = 'CITARI' AND table_name = 'V_CLIENTES_SENSIBLES_DESCIFRADO') ORDER BY 2, 1;

-- ACTO 5. Contrasenas debiles: el perfil las rechaza
-- Usuario desechable con el perfil del proyecto; ninguno de los dos llega a crearse.
CREATE USER usr_demo_p2 IDENTIFIED BY "debil" PROFILE perfil_administrativo;
CREATE USER usr_demo_p2 IDENTIFIED BY "Abcdefghij12" PROFILE perfil_administrativo;
SELECT COUNT(*) AS usr_demo_p2_existe FROM dba_users WHERE username = 'USR_DEMO_P2';

-- ACTO 6. Segunda capa: Data Redaction por rol
-- Politicas activas: enmascaran correo y telefono solo si la sesion tiene ROL_AUDITOR.
SELECT object_name, policy_name, enable, expression FROM redaction_policies WHERE object_owner = 'CITARI' ORDER BY 1;
-- Se aplica al resultado de la consulta, no a lo guardado: indices y busquedas no cambian. Se ve en la parte B.

-- ACTO 7. Inyeccion SQL: la misma entrada, dos formas de usarla
DECLARE
  v_malo        VARCHAR2(100) := q'[x' OR '1'='1]';
  v_concatenado NUMBER;
  v_enlazado    NUMBER;
BEGIN
  EXECUTE IMMEDIATE 'SELECT COUNT(*) FROM citari.clientes_correos WHERE correo = ''' || v_malo || '''' INTO v_concatenado;
  EXECUTE IMMEDIATE 'SELECT COUNT(*) FROM citari.clientes_correos WHERE correo = :correo' INTO v_enlazado USING v_malo;
  DBMS_OUTPUT.PUT_LINE('Entrada: ' || v_malo);
  DBMS_OUTPUT.PUT_LINE('Concatenada al SQL (vulnerable): ' || v_concatenado || ' filas  <- devuelve todo');
  DBMS_OUTPUT.PUT_LINE('Variable de enlace (la que usamos): ' || v_enlazado || ' filas  <- busca el texto literal');
END;
/
-- En un valor numerico, el texto malicioso ni siquiera llega a ejecutarse (ORA-01722):
SELECT COUNT(*) FROM citari.clientes WHERE cliente_id = TO_NUMBER('1 OR 1=1; DROP TABLE clientes');
SELECT COUNT(*) AS clientes_intactos FROM citari.clientes;

-- Fin de la parte A. Siguiente: pestana USR_AUDITOR (parte B).

-- =====================================================================================================
-- PARTE B  -  conexion USR_AUDITOR  (copiar desde aqui hasta la parte C)
-- =====================================================================================================

-- ACTO 8. El auditor: puede revisar, no puede ver datos sensibles ni escribir
SELECT USER AS conectado_como FROM dual;
-- Correo y telefono enmascarados por Data Redaction:
SELECT correo FROM citari.clientes_correos ORDER BY cliente_correo_id FETCH FIRST 3 ROWS ONLY;
SELECT telefono FROM citari.clientes_telefonos ORDER BY cliente_telefono_id FETCH FIRST 3 ROWS ONLY;
-- No puede leer la tabla cifrada, la vista descifrada ni la llave (ORA-00942):
SELECT * FROM citari.clientes_datos_sensibles FETCH FIRST 1 ROWS ONLY;
SELECT * FROM citari.v_clientes_sensibles_descifrado FETCH FIRST 1 ROWS ONLY;
SELECT * FROM citari_sec.llaves;
-- Ni siquiera sabe que existe la funcion de descifrado (ORA-00904):
SELECT citari_sec.pkg_cifrado.descifrar('00') FROM dual;
-- Solo lectura: escribir falla con ORA-01031:
UPDATE citari.clientes SET nombre = 'x' WHERE cliente_id = 1;
ROLLBACK;

-- =====================================================================================================
-- PARTE C  -  conexion USR_SUPERADMIN  (copiar desde aqui hasta el final)
-- =====================================================================================================

-- ACTO 9. El superadmin: ve en claro solo por el camino autorizado
SELECT USER AS conectado_como FROM dual;
-- Descifra por la vista autorizada:
SELECT cliente_id, documento_identidad FROM citari.v_clientes_sensibles_descifrado ORDER BY cliente_id FETCH FIRST 3 ROWS ONLY;
-- Ve correo y telefono completos (la redaccion es solo para el auditor):
SELECT correo FROM citari.clientes_correos ORDER BY cliente_correo_id FETCH FIRST 3 ROWS ONLY;
-- Pero ni el superadmin lee la llave (ORA-00942):
SELECT * FROM citari_sec.llaves;

-- CIERRE
-- Tres capas: TDE y TLS de ADB, cifrado de columna con llave aislada, y redaccion por rol.
-- Limite honesto: ADMIN puede leer la llave. Protegemos de auditores, copias y lectura casual,
-- no del administrador de la base. Siguiente paso: custodiar la llave en OCI Vault.
