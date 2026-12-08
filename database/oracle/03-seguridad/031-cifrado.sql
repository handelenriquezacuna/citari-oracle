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
