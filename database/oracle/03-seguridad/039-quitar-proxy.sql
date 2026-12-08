-- Revoca el proxy ADMIN[usuario] habilitado por 030-proxy-pruebas.sql.
-- Lo ejecuta ADMIN. Orden: al final de las pruebas de P2. Re-ejecutable (ignora ORA-01031/ORA-28150 si ya no existe).
SET DEFINE OFF
WHENEVER SQLERROR CONTINUE

ALTER USER citari         REVOKE CONNECT THROUGH admin;
ALTER USER usr_auditor    REVOKE CONNECT THROUGH admin;
ALTER USER usr_superadmin REVOKE CONNECT THROUGH admin;

SELECT COUNT(*) AS proxys_restantes FROM proxy_users WHERE proxy = 'ADMIN' AND client IN ('CITARI','USR_AUDITOR','USR_SUPERADMIN');
