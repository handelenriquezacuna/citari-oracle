# Permisos por tabla y auditoría

## Perfiles, roles y usuarios

Los scripts del Avance 1 se reconstruyeron en `database/oracle/00-admin/` (001 a 003) con los parámetros del informe entregado: `PERFIL_ADMINISTRATIVO` (3 intentos fallidos, bloqueo de 1 día, contraseña vigente 60 días con 5 de gracia, 1 sesión, 15 minutos de inactividad) y `PERFIL_OPERATIVO` (3, 1 día, 90, 7, 2 sesiones, 30 minutos), ambos con `ORA12C_STRONG_VERIFY_FUNCTION`. La consulta a `DBA_PROFILES` devolvió las 14 filas esperadas. El parámetro `resource_limit` está en `TRUE` en la base, de modo que `SESSIONS_PER_USER` e `IDLE_TIME`, que dependen de él, sí se aplican; los límites de contraseña se aplican siempre. Los tres usuarios (`USR_SUPERADMIN`, `USR_DUENO`, `USR_AUDITOR`) reciben su perfil, su rol y `CREATE SESSION`; las contraseñas se pasan como variables de sustitución y nunca se guardan. Los scripts son re-ejecutables: si el usuario existe, solo se reaplican perfil y desbloqueo, sin tocar la contraseña.

## Matriz de permisos

Todos los permisos se conceden a roles, con el prefijo `citari.`, porque ADMIN no es dueño de las tablas. La Tabla 1 resume la matriz (S = SELECT, I = INSERT, U = UPDATE, D = DELETE); el detalle por tabla está en `004-grants-tablas.sql` y se verificó con `DBA_TAB_PRIVS` (64 filas de privilegio agrupadas por rol y tabla).

**Tabla 1. Matriz de privilegios de los roles sobre las 24 tablas de CITARI**

| Grupo de tablas | ROL_SUPERADMIN | ROL_DUENO_DOMINIO | ROL_AUDITOR |
|---|---|---|---|
| Catálogos (`tipos_negocios`, `estados_dominios`, `estados_reservaciones`) | S I U D | S | S |
| Tablas operativas (`clientes*`, `categorias_servicios`, `servicios`, `localidades*`, `horarios`, `bloques_de_disponibilidad`, `reservaciones`, `codigos_de_rastreos`, `direcciones`, `dominios_correos`, `dominios_telefonos`) | S I U D | S I U D | S |
| `dominios` | S I U D | S U | S |
| `superadmins`, `duenos_de_dominios` (con hash de contraseña) | S I U D | sin acceso | sin acceso |
| `superadmins_correos`, `duenos_de_dominios_correos`, `duenos_de_dominios_telefonos` | S I U D | sin acceso | S |
| `registros` | S I U D | sin acceso | S |

Se parte de la propuesta de la guía y se ajusta en tres puntos. Primero, el dueño de dominio puede modificar su propia ficha (`dominios`, UPDATE) pero no crear ni borrar dominios, porque eso corresponde a la administración general. Segundo, el dueño no ve ninguna tabla de dueños de dominio: `duenos_de_dominios` contiene el hash bcrypt de otros dueños y no se le necesita para operar. Tercero, el auditor no recibe SELECT sobre `superadmins` ni `duenos_de_dominios`, pese a que la guía le asigna lectura general: la revisión no requiere hashes de contraseña, el SELECT no admite concesión por columna y no existe una vista que los oculte, así que se excluyen las dos tablas completas; cualquier intento de acceso queda registrado por la política de auditoría. Además, `ROL_AUDITOR` recibe el rol `AUDIT_VIEWER`, que existe en Autonomous Database y habilita la lectura de `UNIFIED_AUDIT_TRAIL` (1455 eventos visibles en la prueba).

El aislamiento multi-tenant (un dueño no debe ver datos de otro negocio) no puede lograrse con permisos de tabla, porque `USR_DUENO` es una sola cuenta de base de datos compartida por todos los dominios. Se decidió resolverlo en la capa de aplicación: la API se conecta como `CITARI`, autentica al dueño con su credencial y filtra siempre por el `dominio_id` de su sesión. Las vistas filtradas por dominio exigirían un contexto de aplicación o una cuenta de base de datos por dominio, lo cual excede el alcance del proyecto. El límite se reconoce: las cuentas `USR_*` son de administración y revisión, y no sustituyen el filtrado por tenant de la aplicación.

## Políticas de auditoría

Se emplea auditoría unificada (`CREATE AUDIT POLICY` y `AUDIT POLICY`), implementada una sola vez y válida para los dos puntos del enunciado que la piden (administración de usuarios y seguridad).

**Tabla 2. Políticas creadas (prefijo POL_CITARI_)**

| Política | Qué audita | Alcance y justificación |
|---|---|---|
| `POL_CITARI_LOGON_FALLIDOS` | `LOGON` | Solo intentos no exitosos, todos los usuarios. Detecta ataques de fuerza bruta sin registrar cada conexión exitosa de la aplicación. |
| `POL_CITARI_DDL_TABLAS` | `CREATE`, `ALTER`, `DROP TABLE` | Todos los usuarios, éxito y fallo. No se limita al esquema CITARI porque el DDL emitido por ADMIN sobre `citari.*` no se detectaría por esquema; es un evento poco frecuente y no infla la pista. |
| `POL_CITARI_PRIVILEGIOS` | `GRANT`, `REVOKE`, `CREATE/ALTER/DROP USER`, `CREATE/DROP ROLE` | Cambios de privilegios y de cuentas, que son los eventos de mayor riesgo. |
| `POL_CITARI_ACCESO_SENSIBLE` | `SELECT`, `INSERT`, `UPDATE`, `DELETE` sobre `superadmins`, `duenos_de_dominios` y `registros` | `EXCEPT citari`: la aplicación consulta esas tablas en cada inicio de sesión y acción (en `registros` escribe continuamente), de modo que auditarla inflaría la pista sin valor. El acceso de cualquier otra cuenta, incluidos los intentos rechazados, sí se registra. |

Autonomous Database ya trae 13 habilitaciones de política (Tabla 3 de la evidencia): `COMMON_USER_LOGONS`, `ADB_ADMIN_AUDIT`, `ADB_MCP_SERVER_ACCESS_AUDIT`, `ADB_PARURL_ACCESS_AUDIT`, `ADB_PARURL_PKG_ACCESS_AUDIT`, `ORA$DICTIONARY_SENS_COL_ACCESS`, `ORA$DICTIONARY_SNET_RPC_ACCESS`, `ORA_DV_DEFAULT_PROTECTION`, `ORA_DV_SCHEMA_CHANGES` y `ORA_LOGON_FAILURES`. Esta última ya cubre los logins fallidos de todos los usuarios; `POL_CITARI_LOGON_FALLIDOS` queda como política propia y explícita, y Oracle no duplica el registro del evento. Las cuatro políticas `POL_CITARI_*` son las únicas agregadas por este trabajo.

## Resultados de las pruebas

**Tabla 3. Resultados de las pruebas por usuario (scripts 006a a 006c)**

| Usuario | Acción | Resultado |
|---|---|---|
| `USR_AUDITOR` | SELECT en `clientes` y `registros` | Permitido (50 filas) |
| `USR_AUDITOR` | INSERT, UPDATE y DELETE | Rechazado: ORA-41900 (privilegio faltante) |
| `USR_AUDITOR` | CREATE TABLE y GRANT | Rechazado: ORA-01031 |
| `USR_AUDITOR` | SELECT en `superadmins` y `duenos_de_dominios` | Rechazado: ORA-00942 |
| `USR_AUDITOR` | SELECT en `unified_audit_trail` | Permitido (vía `AUDIT_VIEWER`) |
| `USR_DUENO` | SELECT y UPDATE en `clientes` (con ROLLBACK) | Permitido |
| `USR_DUENO` | INSERT en un catálogo | Rechazado: ORA-41900 |
| `USR_DUENO` | SELECT en `superadmins`, `duenos_de_dominios` y `registros` | Rechazado: ORA-00942 |
| `USR_SUPERADMIN` | SELECT en tablas sensibles; INSERT en `tipos_negocios` y ROLLBACK | Permitido; tras el rollback la fila no existe |

Una observación honesta: la guía anticipa ORA-01031 para el INSERT del auditor, pero Oracle 23ai en Autonomous Database responde con el error más específico ORA-41900 (“missing INSERT privilege”); es el mismo rechazo, con mayor detalle. ORA-01031 sí aparece cuando falta un privilegio de sistema (CREATE TABLE, GRANT).

La pista de auditoría registró, con la política indicada, los eventos generados: GRANT y REVOKE de ADMIN (`POL_CITARI_PRIVILEGIOS`), CREATE, ALTER y DROP TABLE (`POL_CITARI_DDL_TABLAS`), los SELECT exitosos de `USR_SUPERADMIN` y los intentos rechazados de `USR_AUDITOR` y `USR_DUENO` sobre tablas sensibles (código 2004, violación de seguridad), además de los intentos rechazados de CREATE TABLE (1031).

## Límites y pendientes

El inicio de sesión fallido no se provocó desde el ejecutor, que no permite contraseñas incorrectas y no se alteraron contraseñas; queda como prueba pendiente en SQL Developer (pasos en el archivo de evidencias). La pista ya contiene logins fallidos (ORA-01017) registrados por `ORA_LOGON_FAILURES`, que no son de esta prueba. Los eventos de la pista son compartidos con otros trabajos del equipo sobre los mismos usuarios. El aislamiento por dominio depende de la aplicación. El script `099-teardown.sql` se verificó re-ejecutable, aunque una corrida durante trabajo concurrente terminó con error no reproducido, probablemente por una sesión ajena abierta con un usuario que se intentaba eliminar.

## Referencias

Oracle. (s. f.). *Oracle Database Security Guide* (Configuring audit policies; Managing user privileges and roles). Oracle Help Center. https://docs.oracle.com/en/database/oracle/oracle-database/

Oracle. (s. f.). *Oracle Database SQL Language Reference* (CREATE AUDIT POLICY; CREATE PROFILE). Oracle Help Center. https://docs.oracle.com/en/database/oracle/oracle-database/
