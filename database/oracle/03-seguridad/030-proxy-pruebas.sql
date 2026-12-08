-- Habilita la conexion por proxy ADMIN[usuario] para ejecutar las pruebas de P2 sin conocer ni cambiar
-- las contrasenas de CITARI, USR_AUDITOR y USR_SUPERADMIN. En SQL Developer: usuario ADMIN[USR_AUDITOR],
-- contrasena la de ADMIN. La sesion obtiene los roles y privilegios del usuario destino, no los de ADMIN.
-- Lo ejecuta ADMIN. Orden: antes de 032b/032c/032d. Al terminar, ejecutar 039-quitar-proxy.sql.
-- Re-ejecutable.
SET DEFINE OFF
WHENEVER SQLERROR EXIT FAILURE

ALTER USER citari         GRANT CONNECT THROUGH admin;
ALTER USER usr_auditor    GRANT CONNECT THROUGH admin;
ALTER USER usr_superadmin GRANT CONNECT THROUGH admin;

SELECT proxy, client FROM proxy_users WHERE proxy = 'ADMIN' ORDER BY client;
