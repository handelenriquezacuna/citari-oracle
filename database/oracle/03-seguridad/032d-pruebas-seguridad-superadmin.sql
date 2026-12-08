-- Prueba complementaria como USR_SUPERADMIN: descifra por la vista y ve correo/telefono en claro.
-- Lo ejecuta USR_SUPERADMIN (o ADMIN[USR_SUPERADMIN] por proxy, ver 030). Orden: tras 031c y 033.
-- Espera errores: WHENEVER SQLERROR CONTINUE.
SET DEFINE OFF
SET LINESIZE 200
WHENEVER SQLERROR CONTINUE

SELECT USER AS usuario FROM dual;
PROMPT == Descifra por la vista (el SELECT de la vista basta)
SELECT cliente_id, documento_identidad FROM citari.v_clientes_sensibles_descifrado ORDER BY cliente_id FETCH FIRST 3 ROWS ONLY;
PROMPT == Sin SELECT sobre la tabla cifrada (esperado ORA-00942: minimo privilegio)
SELECT citari_sec.pkg_cifrado.descifrar(documento_identidad_cifrado) AS documento FROM citari.clientes_datos_sensibles FETCH FIRST 1 ROWS ONLY;
PROMPT == Correo y telefono en claro para el superadmin
SELECT correo FROM citari.clientes_correos ORDER BY cliente_correo_id FETCH FIRST 3 ROWS ONLY;
SELECT telefono FROM citari.clientes_telefonos ORDER BY cliente_telefono_id FETCH FIRST 3 ROWS ONLY;
PROMPT == Ni el superadmin lee la llave (esperado ORA-00942)
SELECT * FROM citari_sec.llaves;
