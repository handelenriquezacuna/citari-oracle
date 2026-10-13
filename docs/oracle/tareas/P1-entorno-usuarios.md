# P1: Entorno, esquemas y usuarios

Responsable: _(nombre)_

Branch `feature/a1-entorno-usuarios` · se ejecuta conectado como **ADMIN** · requisitos 3, 4 y 5.1

**Depende de / desbloquea a:** el repo ya existe (enablement), así que P1 arranca el día 1 con los usuarios, en paralelo con P2, P3 y P4. La fila 6 (grants) depende de que P2 haga merge de las tablas. P1 desbloquea a P2, P3 y P4, que se conectan con los usuarios y roles que P1 crea.

Reglas generales en [README.md](README.md).

| # | Archivo | Qué hacer |
|---|---|---|
| 1 | (repo) | ~~**Día 1, antes que nadie.** Clonar el repo actual y hacer push a `citari-oracle`. Mover `database/scripts/` a `database/sqlserver-legacy/` y crear `database/oracle/{00-admin,01-ddl,02-datos,diagrams}`, `docs/oracle/evidencias/` y `docs/oracle/informe/`. En `.gitignore` agregar `wallet*/`, `Wallet_*.zip` y `*.sso`.~~ Hecho en enablement |
| 2 | `database/oracle/README-conexion.md` | ~~Paso a paso: descargar el wallet, crear la conexión "Cloud Wallet" en SQL Developer y qué servicio usar (`_medium`). Sin contraseñas.~~ Hecho en enablement |
| 3 | `00-admin/001-perfiles.sql` | `CREATE PROFILE` para `prf_citari_admin` (sesiones 3, idle 30, connect 480), `prf_citari_app` (sesiones 20, idle 15) y `prf_citari_reportes` (sesiones 2, idle 10, `CPU_PER_CALL` 3000, `LOGICAL_READS_PER_CALL` 100000). Todos con `FAILED_LOGIN_ATTEMPTS 5`, `PASSWORD_LOCK_TIME 1/24` y `PASSWORD_LIFE_TIME 90`. Un comentario por límite explicando por qué. |
| 4 | `00-admin/002-roles.sql` | `CREATE ROLE` para `rol_citari_admin_negocio`, `rol_citari_app` y `rol_citari_lectura`. Darles `CREATE SESSION`. |
| 5 | `00-admin/003-usuarios.sql` | Usuarios dueños de esquema: `CITARI` (datos, `QUOTA UNLIMITED ON DATA`) y `CITARI_AUD` (auditoría, `QUOTA 100M`). Usuarios con rol: `CITARI_ADMIN`, `CITARI_APP` y `CITARI_REPORTES`, sin quota, cada uno con su `PROFILE` y su rol por defecto. |
| 6 | `00-admin/004-grants-iniciales.sql` | **Cuando P2 tenga las tablas.** `SELECT` sobre las tablas de `CITARI` para `rol_citari_lectura`, `SELECT/INSERT/UPDATE` para `rol_citari_admin_negocio` y `SELECT/INSERT` sobre reservaciones y clientes para `rol_citari_app`. |
| 7 | `00-admin/099-teardown.sql` | `DROP USER … CASCADE`, `DROP ROLE` y `DROP PROFILE` para poder re-ejecutar todo desde cero. |
| 8 | `docs/oracle/evidencias/a1-usuarios.md` | Pegar la salida de `DBA_USERS`, `DBA_PROFILES`, `DBA_ROLE_PRIVS` y `DBA_TS_QUOTAS` filtrada por CITARI%. Prueba: abrir 3 sesiones con `CITARI_REPORTES`; la tercera debe dar ORA-02391 (con captura). |
| 9 | `docs/oracle/informe/03-configuracion.md` | Explicar el esquema, los usuarios, los roles y los perfiles, y por qué en ADB se usa `DATA` con quotas (no se pueden crear tablespaces). |

## Listo cuando

- [ ] `00-admin/001-perfiles.sql` con los 3 perfiles y un comentario por límite
- [ ] `00-admin/002-roles.sql` con los 3 roles y `CREATE SESSION`
- [ ] `00-admin/003-usuarios.sql` con `CITARI`, `CITARI_AUD`, `CITARI_ADMIN`, `CITARI_APP` y `CITARI_REPORTES`
- [ ] `00-admin/004-grants-iniciales.sql` ejecutado después del merge de las tablas de P2
- [ ] `00-admin/099-teardown.sql` permite re-ejecutar todo desde cero
- [ ] `docs/oracle/evidencias/a1-usuarios.md` con las salidas de `DBA_*` y la captura del ORA-02391
- [ ] `docs/oracle/informe/03-configuracion.md` escrito
- [ ] PR abierto a main y revisado por Handel
