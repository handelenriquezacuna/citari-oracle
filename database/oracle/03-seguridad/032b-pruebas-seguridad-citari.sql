-- Pruebas de seguridad como CITARI (la app): SELECT ilegible, descifrado, redaccion transparente e inyeccion SQL (pruebas 1, 2 y 7).
-- Lo ejecuta CITARI. Orden: tras 031b y 033. Las pruebas de escritura hacen ROLLBACK.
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

PROMPT == Prueba 7a: texto malicioso en un parametro VARCHAR2 de sp_crear_cliente se guarda como dato
DECLARE
  v_id    NUMBER;
  v_dom   NUMBER;
  v_malo  VARCHAR2(100) := q'[x' OR '1'='1' --]';
  v_n     NUMBER;
  v_antes NUMBER;
  v_despues NUMBER;
BEGIN
  SELECT MIN(dominio_id) INTO v_dom FROM dominios;
  SELECT COUNT(*) INTO v_antes FROM clientes;
  sp_crear_cliente(v_dom, 'Prueba', q'[Robert'); DROP TABLE clientes;--]', NULL, v_malo, '88880000', NULL, v_id);
  SELECT COUNT(*) INTO v_n FROM clientes_correos WHERE correo = v_malo;
  SELECT COUNT(*) INTO v_despues FROM clientes;
  DBMS_OUTPUT.PUT_LINE('clientes antes=' || v_antes || ' despues=' || v_despues || ' (solo +1: no se ejecuto como SQL)');
  DBMS_OUTPUT.PUT_LINE('filas con el correo malicioso literal=' || v_n);
  FOR r IN (SELECT apellido_1 FROM clientes WHERE cliente_id = v_id) LOOP
    DBMS_OUTPUT.PUT_LINE('apellido_1 guardado literal=' || r.apellido_1);
  END LOOP;
  ROLLBACK;
  SELECT COUNT(*) INTO v_despues FROM clientes;
  DBMS_OUTPUT.PUT_LINE('tras ROLLBACK clientes=' || v_despues);
END;
/

PROMPT == Prueba 7b: texto malicioso donde se espera un NUMBER se rechaza por tipo (ORA-01722)
SELECT fn_dominio_activo('1 OR 1=1; DROP TABLE clientes') FROM dual;
PROMPT == La tabla clientes sigue intacta
SELECT COUNT(*) AS clientes FROM clientes;
