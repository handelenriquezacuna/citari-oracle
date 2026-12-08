-- Concede a los roles (nunca a usuarios) el minimo privilegio sobre las 24 tablas de CITARI y deja ROL_AUDITOR leer la pista de auditoria.
-- Se ejecuta como ADMIN (por eso el prefijo citari.). Orden: 4 de 5 (001 -> 005); 099 lo revierte.
-- Re-ejecutable: GRANT es idempotente. Multi-tenant: lo resuelve la capa de aplicacion, ver informe-final/p1-usuarios-auditoria.md.
WHENEVER SQLERROR EXIT FAILURE

-- ROL_SUPERADMIN: CRUD completo sobre las 24 tablas (administracion general de la plataforma).
GRANT SELECT, INSERT, UPDATE, DELETE ON citari.tipos_negocios TO rol_superadmin;
GRANT SELECT, INSERT, UPDATE, DELETE ON citari.estados_dominios TO rol_superadmin;
GRANT SELECT, INSERT, UPDATE, DELETE ON citari.estados_reservaciones TO rol_superadmin;
GRANT SELECT, INSERT, UPDATE, DELETE ON citari.direcciones TO rol_superadmin;
GRANT SELECT, INSERT, UPDATE, DELETE ON citari.superadmins TO rol_superadmin;
GRANT SELECT, INSERT, UPDATE, DELETE ON citari.superadmins_correos TO rol_superadmin;
GRANT SELECT, INSERT, UPDATE, DELETE ON citari.dominios TO rol_superadmin;
GRANT SELECT, INSERT, UPDATE, DELETE ON citari.dominios_correos TO rol_superadmin;
GRANT SELECT, INSERT, UPDATE, DELETE ON citari.dominios_telefonos TO rol_superadmin;
GRANT SELECT, INSERT, UPDATE, DELETE ON citari.duenos_de_dominios TO rol_superadmin;
GRANT SELECT, INSERT, UPDATE, DELETE ON citari.duenos_de_dominios_correos TO rol_superadmin;
GRANT SELECT, INSERT, UPDATE, DELETE ON citari.duenos_de_dominios_telefonos TO rol_superadmin;
GRANT SELECT, INSERT, UPDATE, DELETE ON citari.clientes TO rol_superadmin;
GRANT SELECT, INSERT, UPDATE, DELETE ON citari.clientes_correos TO rol_superadmin;
GRANT SELECT, INSERT, UPDATE, DELETE ON citari.clientes_telefonos TO rol_superadmin;
GRANT SELECT, INSERT, UPDATE, DELETE ON citari.categorias_servicios TO rol_superadmin;
GRANT SELECT, INSERT, UPDATE, DELETE ON citari.servicios TO rol_superadmin;
GRANT SELECT, INSERT, UPDATE, DELETE ON citari.localidades TO rol_superadmin;
GRANT SELECT, INSERT, UPDATE, DELETE ON citari.localidades_telefonos TO rol_superadmin;
GRANT SELECT, INSERT, UPDATE, DELETE ON citari.horarios TO rol_superadmin;
GRANT SELECT, INSERT, UPDATE, DELETE ON citari.bloques_de_disponibilidad TO rol_superadmin;
GRANT SELECT, INSERT, UPDATE, DELETE ON citari.reservaciones TO rol_superadmin;
GRANT SELECT, INSERT, UPDATE, DELETE ON citari.codigos_de_rastreos TO rol_superadmin;
GRANT SELECT, INSERT, UPDATE, DELETE ON citari.registros TO rol_superadmin;

-- ROL_DUENO_DOMINIO: CRUD sobre tablas operativas; solo SELECT en catalogos y dominios (UPDATE para su ficha).
-- Sin acceso a superadmins*, duenos_de_dominios* (hash de contrasena) ni registros.
GRANT SELECT ON citari.tipos_negocios TO rol_dueno_dominio;
GRANT SELECT ON citari.estados_dominios TO rol_dueno_dominio;
GRANT SELECT ON citari.estados_reservaciones TO rol_dueno_dominio;
GRANT SELECT, INSERT, UPDATE, DELETE ON citari.direcciones TO rol_dueno_dominio;
GRANT SELECT, UPDATE ON citari.dominios TO rol_dueno_dominio;
GRANT SELECT, INSERT, UPDATE, DELETE ON citari.dominios_correos TO rol_dueno_dominio;
GRANT SELECT, INSERT, UPDATE, DELETE ON citari.dominios_telefonos TO rol_dueno_dominio;
GRANT SELECT, INSERT, UPDATE, DELETE ON citari.clientes TO rol_dueno_dominio;
GRANT SELECT, INSERT, UPDATE, DELETE ON citari.clientes_correos TO rol_dueno_dominio;
GRANT SELECT, INSERT, UPDATE, DELETE ON citari.clientes_telefonos TO rol_dueno_dominio;
GRANT SELECT, INSERT, UPDATE, DELETE ON citari.categorias_servicios TO rol_dueno_dominio;
GRANT SELECT, INSERT, UPDATE, DELETE ON citari.servicios TO rol_dueno_dominio;
GRANT SELECT, INSERT, UPDATE, DELETE ON citari.localidades TO rol_dueno_dominio;
GRANT SELECT, INSERT, UPDATE, DELETE ON citari.localidades_telefonos TO rol_dueno_dominio;
GRANT SELECT, INSERT, UPDATE, DELETE ON citari.horarios TO rol_dueno_dominio;
GRANT SELECT, INSERT, UPDATE, DELETE ON citari.bloques_de_disponibilidad TO rol_dueno_dominio;
GRANT SELECT, INSERT, UPDATE, DELETE ON citari.reservaciones TO rol_dueno_dominio;
GRANT SELECT, INSERT, UPDATE, DELETE ON citari.codigos_de_rastreos TO rol_dueno_dominio;

-- ROL_AUDITOR: solo SELECT, incluida registros. Se excluyen superadmins y duenos_de_dominios porque contienen
-- el hash de contrasena y la revision no lo necesita; el acceso a esas tablas queda auditado (005).
GRANT SELECT ON citari.tipos_negocios TO rol_auditor;
GRANT SELECT ON citari.estados_dominios TO rol_auditor;
GRANT SELECT ON citari.estados_reservaciones TO rol_auditor;
GRANT SELECT ON citari.direcciones TO rol_auditor;
GRANT SELECT ON citari.superadmins_correos TO rol_auditor;
GRANT SELECT ON citari.dominios TO rol_auditor;
GRANT SELECT ON citari.dominios_correos TO rol_auditor;
GRANT SELECT ON citari.dominios_telefonos TO rol_auditor;
GRANT SELECT ON citari.duenos_de_dominios_correos TO rol_auditor;
GRANT SELECT ON citari.duenos_de_dominios_telefonos TO rol_auditor;
GRANT SELECT ON citari.clientes TO rol_auditor;
GRANT SELECT ON citari.clientes_correos TO rol_auditor;
GRANT SELECT ON citari.clientes_telefonos TO rol_auditor;
GRANT SELECT ON citari.categorias_servicios TO rol_auditor;
GRANT SELECT ON citari.servicios TO rol_auditor;
GRANT SELECT ON citari.localidades TO rol_auditor;
GRANT SELECT ON citari.localidades_telefonos TO rol_auditor;
GRANT SELECT ON citari.horarios TO rol_auditor;
GRANT SELECT ON citari.bloques_de_disponibilidad TO rol_auditor;
GRANT SELECT ON citari.reservaciones TO rol_auditor;
GRANT SELECT ON citari.codigos_de_rastreos TO rol_auditor;
GRANT SELECT ON citari.registros TO rol_auditor;

-- Lectura de la pista de auditoria (rol de ADB que da SELECT sobre UNIFIED_AUDIT_TRAIL).
GRANT audit_viewer TO rol_auditor;

SET PAGESIZE 200 LINESIZE 200
COLUMN grantee FORMAT A20
COLUMN table_name FORMAT A32
COLUMN privs FORMAT A40
SELECT grantee, table_name, LISTAGG(privilege, ',') WITHIN GROUP (ORDER BY privilege) AS privs
FROM   dba_tab_privs
WHERE  owner = 'CITARI' AND grantee LIKE 'ROL\_%' ESCAPE '\'
GROUP  BY grantee, table_name
ORDER  BY grantee, table_name;

SELECT grantee, granted_role FROM dba_role_privs WHERE grantee LIKE 'ROL\_%' ESCAPE '\';
