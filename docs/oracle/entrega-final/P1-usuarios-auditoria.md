# P1: Permisos por tabla y auditoría

Responsable: _(nombre)_ · Se conecta como **ADMIN** · Branch: `feature/final-usuarios-auditoria`

Enunciado: *1. Administración de usuarios* (permisos específicos a cada usuario sobre las tablas; políticas de auditoría) y *2. Seguridad* (configurar auditorías).

## Qué entregas

- `database/oracle/00-admin/001-perfiles.sql`, `002-roles.sql` y `003-usuarios.sql`: los scripts del Avance 1 que **todavía no están en el repo**. Súbelos tal como los ejecutaste, sin contraseñas.
- `database/oracle/00-admin/004-grants-tablas.sql`: permisos de cada rol sobre las tablas de `CITARI`.
- `database/oracle/00-admin/005-auditoria.sql`: políticas de auditoría.
- `database/oracle/00-admin/099-teardown.sql`: deshace los grants y las políticas.
- `docs/oracle/evidencias/final/p1-usuarios-auditoria.md` y `docs/oracle/informe-final/p1-usuarios-auditoria.md`.

## Paso 1: matriz de permisos

El informe de Avance 1 dejó dicho que los permisos sobre tablas se asignarían cuando existiera el modelo físico. Ya existe. Define la matriz con el **mínimo privilegio**: una fila por rol y tabla (o grupo de tablas) y una columna por operación.

Punto de partida, para que lo ajustes y justifiques:

| Rol | Qué debería poder hacer |
|---|---|
| `ROL_SUPERADMIN` | SELECT, INSERT, UPDATE y DELETE sobre todas las tablas, incluidos los catálogos y `superadmins` |
| `ROL_DUENO_DOMINIO` | SELECT, INSERT, UPDATE y DELETE sobre las tablas operativas (clientes, servicios, localidades, horarios, bloques, reservaciones, códigos). Solo SELECT en catálogos. **Sin acceso** a `superadmins` ni a `registros` |
| `ROL_AUDITOR` | Solo SELECT, incluida `registros` |

Los permisos van **a los roles**, no a los usuarios. Ejemplo:

```sql
GRANT SELECT ON citari.clientes TO rol_auditor;
```

Piensa en el multi-tenant: un dueño de dominio no debería ver datos de otro negocio. Con permisos de tabla no se logra. Decide cómo lo cubres (por ejemplo, vistas filtradas por dominio) o explica por qué lo resuelve la capa de aplicación.

## Paso 2: verificar los permisos

```sql
SELECT grantee, table_name, privilege
FROM   dba_tab_privs
WHERE  owner = 'CITARI' AND grantee LIKE 'ROL_%'
ORDER  BY grantee, table_name, privilege;
```

Prueba como cada usuario. La prueba que más vale: `USR_AUDITOR` intenta insertar y debe fallar con **ORA-01031** (privilegios insuficientes). Captura el intento permitido y el rechazado.

## Paso 3: auditoría

Oracle 19c o superior usa auditoría unificada. Crea políticas con `CREATE AUDIT POLICY` y actívalas con `AUDIT POLICY`. Cubre al menos:

- Inicios de sesión fallidos.
- Cambios de estructura (CREATE, ALTER y DROP de tablas).
- Cambios de privilegios (GRANT y REVOKE).
- Acceso a las tablas más sensibles (`superadmins`, `duenos_de_dominios`, `registros`).

Para ver la pista de auditoría:

```sql
SELECT event_timestamp, dbusername, action_name, object_name, return_code
FROM   unified_audit_trail
ORDER  BY event_timestamp DESC
FETCH FIRST 20 ROWS ONLY;
```

Autonomous Database ya trae algunas políticas activas por defecto. Lista cuáles hay (`AUDIT_UNIFIED_ENABLED_POLICIES`) y di en el informe cuáles agregaste tú. Puede haber un retraso hasta que los eventos aparezcan. Si no sale nada, espera unos minutos y vuelve a consultar.

El enunciado pide auditoría en dos puntos (1 y 2). Se implementa **una sola vez** y el informe la cita en ambos.

## Verificación final

- [ ] Los 3 usuarios entran y cada uno hace solo lo que su rol permite.
- [ ] `USR_AUDITOR` recibe ORA-01031 al intentar escribir.
- [ ] Un inicio de sesión fallido y un GRANT aparecen en la pista de auditoría.
- [ ] `099-teardown.sql` revierte todo y los scripts se pueden ejecutar de nuevo.

## Texto para el informe (1 a 2 páginas)

Matriz de permisos con la justificación de cada decisión, las políticas de auditoría y por qué esas, y la evidencia de las pruebas.

## Errores comunes

- **ORA-00942** al hacer GRANT: falta el prefijo `citari.` (ADMIN no es dueño de las tablas).
- **ORA-01031** al ejecutar un GRANT: te falta el privilegio. En Autonomous Database, ADMIN suele tenerlo; si no, pregunta antes de buscar atajos.
- Dar permisos a usuarios en lugar de a roles: después no se puede explicar la matriz.
