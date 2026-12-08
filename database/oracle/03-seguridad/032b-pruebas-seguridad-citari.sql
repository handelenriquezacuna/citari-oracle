-- Pruebas de seguridad como CITARI (la app): SELECT ilegible, descifrado, redaccion transparente e inyeccion SQL (pruebas 1, 2 y 7).
-- Lo ejecuta CITARI (o ADMIN[CITARI] por proxy, ver 030). Orden: tras 031b y 033. Solo lecturas.
-- Espera errores: WHENEVER SQLERROR CONTINUE.
SET DEFINE OFF
SET LINESIZE 200
SET SERVEROUTPUT ON
COLUMN documento_identidad_cifrado FORMAT A64
WHENEVER SQLERROR CONTINUE

PROMPT == Prueba 1: SELECT directo sobre la columna cifrada (ilegible)
SELECT cliente_id, documento_identidad_cifrado FROM clientes_datos_sensibles ORDER BY cliente_id FETCH FIRST 3 ROWS ONLY;
SELECT cliente_id, UTL_RAW.CAST_TO_VARCHAR2(UTL_RAW.SUBSTR(documento_identidad_cifrado, 17)) AS como_texto
  FROM clientes_datos_sensibles ORDER BY cliente_id FETCH FIRST 2 ROWS ONLY;

PROMPT == Prueba 2: descifrar con la funcion correcta devuelve el original (ID-<cliente_id con 9 digitos>)
SELECT cliente_id, citari_sec.pkg_cifrado.descifrar(documento_identidad_cifrado) AS documento
  FROM clientes_datos_sensibles ORDER BY cliente_id FETCH FIRST 3 ROWS ONLY;
SELECT COUNT(*) AS total,
       SUM(CASE WHEN citari_sec.pkg_cifrado.descifrar(documento_identidad_cifrado) = 'ID-' || LPAD(cliente_id, 9, '0') THEN 1 ELSE 0 END) AS coinciden
  FROM clientes_datos_sensibles;
PROMPT == Ida y vuelta con tildes y IV aleatorio (dos cifrados del mismo texto difieren)
SELECT citari_sec.pkg_cifrado.descifrar(citari_sec.pkg_cifrado.cifrar('Peña 123')) AS ida_y_vuelta,
       CASE WHEN citari_sec.pkg_cifrado.cifrar('x') <> citari_sec.pkg_cifrado.cifrar('x') THEN 'IV distinto' ELSE 'IV igual' END AS iv
  FROM dual;

PROMPT == La app ve correo y telefono en claro (redaccion no aplica a CITARI)
SELECT correo FROM clientes_correos ORDER BY cliente_correo_id FETCH FIRST 2 ROWS ONLY;
SELECT telefono FROM clientes_telefonos ORDER BY cliente_telefono_id FETCH FIRST 2 ROWS ONLY;

PROMPT == CITARI no puede leer la llave directamente
SELECT COUNT(*) FROM citari_sec.llaves;

PROMPT == Prueba 7a: la misma entrada maliciosa, concatenada (vulnerable) frente a variable de enlace (segura)
DECLARE
  v_malo        VARCHAR2(100) := q'[x' OR '1'='1]';
  v_concatenado NUMBER;
  v_enlazado    NUMBER;
  v_total       NUMBER;
BEGIN
  SELECT COUNT(*) INTO v_total FROM clientes_correos;
  -- Antipatron: la entrada se pega al texto SQL y cambia la logica del WHERE.
  EXECUTE IMMEDIATE 'SELECT COUNT(*) FROM clientes_correos WHERE correo = ''' || v_malo || ''''
    INTO v_concatenado;
  -- Patron usado por el proyecto: variable de enlace, la entrada es solo un valor.
  EXECUTE IMMEDIATE 'SELECT COUNT(*) FROM clientes_correos WHERE correo = :correo'
    INTO v_enlazado USING v_malo;
  DBMS_OUTPUT.PUT_LINE('total de correos            = ' || v_total);
  DBMS_OUTPUT.PUT_LINE('concatenado (inyectado)     = ' || v_concatenado || '  <- devuelve todas las filas');
  DBMS_OUTPUT.PUT_LINE('variable de enlace (segura) = ' || v_enlazado || '  <- busca el texto literal');
END;
/

PROMPT == Prueba 7b: SQL estatico de PL/SQL con texto de DROP TABLE como valor: se busca literal, no se ejecuta
DECLARE
  v_malo VARCHAR2(100) := q'[Robert'); DROP TABLE clientes;--]';
  v_n    NUMBER;
BEGIN
  SELECT COUNT(*) INTO v_n FROM clientes WHERE apellido_1 = v_malo;
  DBMS_OUTPUT.PUT_LINE('coincidencias con el texto malicioso = ' || v_n);
END;
/

PROMPT == Prueba 7c: texto malicioso donde se espera un NUMBER se rechaza por tipo (ORA-01722)
SELECT COUNT(*) FROM clientes WHERE cliente_id = TO_NUMBER('1 OR 1=1; DROP TABLE clientes');
PROMPT == La tabla clientes sigue intacta
SELECT COUNT(*) AS clientes FROM clientes;
