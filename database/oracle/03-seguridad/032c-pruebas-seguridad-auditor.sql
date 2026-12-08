-- Pruebas de seguridad como USR_AUDITOR: no descifra, ve redactado, ORA-01031 al escribir (pruebas 3 y 6).
-- Lo ejecuta USR_AUDITOR (o ADMIN[USR_AUDITOR] por proxy, ver 030). Orden: tras P1 (grants), 031c y 033.
-- Espera errores: WHENEVER SQLERROR CONTINUE.
SET DEFINE OFF
SET LINESIZE 200
WHENEVER SQLERROR CONTINUE

SELECT USER AS usuario FROM dual;

PROMPT == Prueba 3a: el auditor ve correo y telefono redactados (parcial)
SELECT correo FROM citari.clientes_correos ORDER BY cliente_correo_id FETCH FIRST 3 ROWS ONLY;
SELECT telefono FROM citari.clientes_telefonos ORDER BY cliente_telefono_id FETCH FIRST 3 ROWS ONLY;

PROMPT == Prueba 3b: no puede leer el dato cifrado ni la vista descifrada ni la llave
SELECT * FROM citari.clientes_datos_sensibles FETCH FIRST 1 ROWS ONLY;
SELECT * FROM citari.v_clientes_sensibles_descifrado FETCH FIRST 1 ROWS ONLY;
SELECT * FROM citari_sec.llaves;

PROMPT == Prueba 3c: no puede ejecutar el paquete de descifrado
SELECT citari_sec.pkg_cifrado.descifrar('00') FROM dual;

PROMPT == Prueba 6a: privilegio de sistema que no tiene (esperado ORA-01031)
CREATE TABLE prueba_sin_permiso (a NUMBER);
CREATE USER usuario_no_autorizado NO AUTHENTICATION;
PROMPT == Prueba 6b: escribir con solo SELECT sobre la tabla (esperado ORA-01031 en 19c; 23ai/26ai lo informa como ORA-41900)
UPDATE citari.clientes SET nombre = 'x' WHERE cliente_id = 1;
DELETE FROM citari.clientes_correos WHERE cliente_id = 1;
INSERT INTO citari.dominios (nombre) VALUES ('x');
ROLLBACK;
