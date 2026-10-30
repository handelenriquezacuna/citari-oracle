# Citari: flujo de la aplicación, transacciones y concurrencia

Documento técnico de apoyo para la defensa del curso SC-503 Administración de Bases de Datos. Todo lo que se afirma aquí sale del código del repositorio; la referencia va entre paréntesis como `archivo:línea`. Las rutas son relativas a la raíz del repo. Cuando algo no se pudo confirmar en el código, se dice de forma explícita.

Abreviaturas de archivos usados con frecuencia:

| Abreviatura | Archivo |
|---|---|
| `SP` | `database/oracle/api-dev/05-procedimientos.sql` |
| `TR` | `database/oracle/api-dev/06-triggers.sql` |
| `FN` | `database/oracle/api-dev/03-funciones.sql` |
| `TB` | `database/oracle/api-dev/01-tablas.sql` |
| `SS-SP` | `database/sqlserver-legacy/04-procedures.sql` |
| `SS-TR` | `database/sqlserver-legacy/07-triggers.sql` |
| `db.py` | `apps/api/app/db.py` |

---

## 1. Resumen

1. Citari es una plataforma de reservas multi-tenant: cada negocio (barbería, salón, veterinaria, clínica) es un tenant, llamado `dominio` en la base de datos, con su propia URL pública `/book/{slug}`.
2. El negocio publica turnos (`bloques_de_disponibilidad`), y sus clientes finales reservan sin crear cuenta; el cliente recibe un código de rastreo (`CITARI-XXXXXX`) con el que consulta, reagenda o cancela.
3. El problema central que resuelve la base de datos es que dos clientes no pueden quedarse con el mismo turno aunque pulsen "reservar" en el mismo milisegundo.
4. La regla de negocio vive en la base de datos (procedimientos, triggers, índices y restricciones); la API solo orquesta, autentica y traduce errores a HTTP.
5. La misma API funciona contra SQL Server o contra Oracle (incluido Oracle Autonomous Database con wallet) cambiando una variable, `DB_DIALECT` (`apps/api/app/config.py:23`).

---

## 2. Arquitectura

```mermaid
flowchart LR
    U["Navegador<br/>(cliente final, dueño, superadmin)"] -->|"HTTPS"| N["Next.js<br/>apps/frontend<br/>rutas book, track, dashboard,<br/>availability, admin"]
    N -->|"fetch JSON + Bearer JWT<br/>/api/v1/..."| F["FastAPI<br/>apps/api<br/>routers, services, repositories"]
    F --> D{"Capa de datos dual<br/>app/db.py<br/>DB_DIALECT"}
    D -->|"sqlserver<br/>pyodbc"| S["SQL Server<br/>(contenedor local)<br/>database/sqlserver-legacy"]
    D -->|"oracle<br/>oracledb pool"| O1["Oracle Free<br/>(contenedor local)<br/>database/oracle/api-dev"]
    D -->|"oracle + wallet<br/>(tnsnames, mTLS)"| O2["Oracle Autonomous Database<br/>(OCI)"]
```

Tabla de componentes y responsabilidades:

| Componente | Ubicación | Responsabilidad |
|---|---|---|
| Frontend Next.js | `apps/frontend/app`, `apps/frontend/lib/api.ts` | Pantallas públicas (`book/[slug]`, `track/[code]`) y privadas (`dashboard`, `availability`, `bookings`, `admin/tenants`). `request()` agrega el JWT guardado en `localStorage` (`lib/api.ts:12`, `:52`, `:86`) y convierte los errores RFC 7807 en `ApiError` (`lib/api.ts:122`). Los endpoints están centralizados en `lib/endpoints.ts`. |
| Routers FastAPI | `apps/api/app/routers` | Definen rutas y roles. `public.py` y `track.py` no requieren sesión; `bookings.py` exige `CurrentOwner`; `admin.py` exige `CurrentSuperadmin`. |
| Services | `apps/api/app/services` | Reglas que no están en SQL: turno en el pasado (`booking_service.py:102-105`), código de rastreo vencido o inactivo (`booking_service.py:177-194`), login según estado del tenant (`auth_service.py:101`). |
| Repositories | `apps/api/app/repositories` | SQL neutral con `?` o llamada a procedimientos por nombre. Las consultas siempre filtran por `dominio_id`. |
| Capa de datos | `apps/api/app/db.py` | Conexión por request, pool de Oracle, traducción de `?` a `:1..:n` (`db.py:90-104`), `exec_sp` y `exec_sp_output` con commit o rollback (`db.py:227`, `:263`). |
| Manejo de errores | `apps/api/app/errors.py`, `apps/api/app/main.py` | Mapea códigos 500xx y ORA-200xx a 400, 404, 409 o 500 (`errors.py:48-50`, `:135-171`; `main.py:66-87`). |
| Seguridad | `apps/api/app/security.py`, `apps/api/app/deps.py` | JWT HS256 y bcrypt; guardas de rol. |
| Lógica en BD | `SP`, `TR`, `FN`, `TB` | Validaciones, estados, bloqueo de filas, anti doble reserva, auditoría y generación del código de rastreo. |

El motor se elige al arrancar. En Oracle, el pool se crea de forma perezosa en el primer uso (`db.py:143-149`) y cada sesión nueva ejecuta `ALTER SESSION SET CURRENT_SCHEMA` y `TIME_ZONE = '+00:00'` (`db.py:158-161`). Si hay wallet, se pasan `config_dir` y `wallet_location` (`db.py:172-176`). Para correr en contenedor local o en Autonomous Database existen `docker-compose.oracle.yml` y `docker-compose.adb.yml`.

---

## 3. Actores y user journeys

| Actor | Cómo se autentica | Qué puede hacer |
|---|---|---|
| Superadmin | `POST /auth/login` con `role=superadmin`; JWT con `role=superadmin` (`security.py:51-59`) | Listar, activar y suspender tenants (`routers/admin.py:25-71`). |
| Dueño (owner) | `POST /auth/login`; JWT con `role=owner` y `tenantId` (`security.py:57-58`) | Gestionar servicios, localidades, horarios, turnos y reservaciones de su propio tenant. |
| Cliente final | No tiene cuenta. El código de rastreo hace de credencial. | Reservar en `/public/{slug}/bookings` y gestionar su reserva en `/track/{code}`. |

### 3.a El dueño configura y publica turnos

```mermaid
sequenceDiagram
    autonumber
    actor D as Dueño
    actor SA as Superadmin
    participant FE as Next.js
    participant API as FastAPI
    participant DB as Oracle

    D->>FE: Formulario /register
    FE->>API: POST /auth/register-owner
    API->>DB: sp_crear_dominio (estado pendiente) y COMMIT
    API->>DB: sp_crear_dueno (hash bcrypt) y COMMIT
    API-->>FE: 201, "pendiente de activacion por un superadmin"
    SA->>FE: /admin/tenants, acción Activar
    FE->>API: POST /admin/tenants/{id}/activate
    API->>DB: sp_activar_dominio y COMMIT
    D->>FE: Login /login
    FE->>API: POST /auth/login
    API->>DB: busca dueño por correo, bcrypt, fn_dominio_activo
    API-->>FE: JWT (sub, role=owner, tenantId)
    D->>FE: /availability, genera turnos
    FE->>API: POST /availability-blocks (uno por turno)
    API->>API: rechaza si el turno ya pasó (400)
    API->>DB: sp_crear_bloque_disponibilidad y COMMIT
    DB-->>API: ok, o -20041 si se solapa en la misma localidad
```

Referencias: registro (`routers/auth.py:53-71`, `services/auth_service.py:128`; los dos procedimientos se llaman por separado: `SP:11` y `SP:55`), activar (`repositories/tenant_repository.py:189-199`, `SP:86`), login (`services/auth_service.py:62-93`, `:101-111`), turnos (`routers/availability_blocks.py:58-77`, `services/availability_service.py:16-22`, `SP:207-246`; la validación de solape está en `SP:232-239`). El frontend dispara la creación de turnos con un pool de 4 peticiones en paralelo (`components/admin/AvailabilityManager.tsx:197-210`).

Observación: `register_owner` llama a dos procedimientos y cada uno hace su propio commit (`db.py:301`), de modo que un fallo en `sp_crear_dueno` deja un dominio `pendiente` sin dueño. No es parte del flujo de reservas, pero es una limitación de atomicidad real (ver sección 5.4).

### 3.b El cliente reserva

```mermaid
sequenceDiagram
    autonumber
    actor C as Cliente
    participant FE as Next.js book/[slug]
    participant API as FastAPI
    participant DB as Oracle

    C->>FE: elige servicio, fecha y hora, datos personales
    FE->>API: GET /public/{slug}, /services, /availability
    API->>DB: lectura de v_estado_disponibilidad (activo=1, reservado=0)
    C->>FE: confirma
    FE->>API: POST /public/{slug}/bookings
    API->>API: tenant activo? turno en el futuro?
    API->>DB: BEGIN sp_crear_reservacion(...)
    Note over DB: sp_crear_cliente, FOR UPDATE del bloque,<br/>INSERT reservacion, UPDATE bloque activo=0
    Note over DB: triggers: código de rastreo, auditoría, anti doble reserva
    DB-->>API: reserva_id (OUT)
    API->>DB: COMMIT
    API->>DB: SELECT v_detalle_reservaciones con código de rastreo
    API-->>FE: 201 con codigoRastreo
    FE-->>C: pantalla de confirmación con enlace a /track/CITARI-XXXXXX
```

Referencias: `routers/public.py:68-84`; verificación de tenant activo, con 404 si no existe o no está activo (`public.py:32-39`, `repositories/tenant_repository.py:110`); `services/booking_service.py:114-146`; `repositories/booking_repository.py:218-254`; `SP:292-416`. El frontend manda el POST desde `components/booking/CustomerStep.tsx:65` y muestra `err.detail` si falla (`:81`).

### 3.c El cliente consulta, reagenda o cancela con el código

```mermaid
sequenceDiagram
    autonumber
    actor C as Cliente
    participant FE as Next.js track/[code]
    participant API as FastAPI
    participant DB as Oracle

    C->>FE: abre /track/CITARI-XXXXXX
    FE->>API: GET /track/{code}
    API->>DB: SELECT en v_detalle_reservaciones por codigo_rastreo
    API->>API: código existe, activo y no vencido (30 días)? si no, 404
    API-->>FE: detalle de la reserva
    alt Cancelar
        FE->>API: POST /track/{code}/cancel
        API->>DB: sp_cancelar_reservacion(reserva_id, dominio_id) y COMMIT
        Note over DB: tr_liberar_bloque_al_cancelar<br/>bloque activo=1, reserva.bloque=NULL
    else Reagendar
        FE->>API: POST /track/{code}/reschedule {newAvailabilityBlockId}
        API->>API: el nuevo turno no es del pasado
        API->>DB: sp_reagendar_reservacion(...) y COMMIT
        Note over DB: FOR UPDATE del bloque nuevo,<br/>trigger libera el bloque anterior
    end
    API->>DB: relee la reserva por código
    API-->>FE: reserva actualizada, o 400/404/409 con mensaje
```

Referencias: `routers/track.py:17-36`; `services/booking_service.py:149-175`; el vencimiento de 30 días lo fija el trigger al crear el código (`TR:16`) y se valida en `booking_service.py:186-194`. Un código inexistente, inactivo o vencido devuelve 404 igual, para no revelar que existió.

### 3.d El dueño confirma o completa

```mermaid
sequenceDiagram
    autonumber
    actor D as Dueño
    participant FE as Next.js /bookings
    participant API as FastAPI
    participant DB as Oracle

    D->>FE: pulsa Confirmar (o Completar)
    FE->>API: POST /bookings/{id}/confirm con Bearer JWT
    API->>API: deps.get_current_owner, tenant_id sale del JWT
    API->>DB: sp_confirmar_reservacion(reserva_id, dominio_id)
    alt estado pendiente o reagendada
        DB-->>API: UPDATE a confirmada
        API->>DB: COMMIT
        Note over DB: tr_reservaciones_auditar_update<br/>registra el cambio de estado
        API-->>FE: 200 reserva confirmada
    else otro estado
        DB-->>API: ORA-20003
        API->>DB: ROLLBACK
        API-->>FE: 400, "El estado actual de la reservacion no permite confirmarla."
    end
```

Referencias: `routers/bookings.py:81-106`, `deps.py:52-65`, `SP:420-448`, `SP:573-598`, `TR:43-58`. El frontend llama `endpoints.bookings[action]` en `components/admin/BookingsManager.tsx:71`.

### 3.e El superadmin suspende o activa un tenant

```mermaid
sequenceDiagram
    autonumber
    actor SA as Superadmin
    participant FE as Next.js /admin/tenants
    participant API as FastAPI
    participant DB as Oracle

    SA->>FE: Suspender
    FE->>API: POST /admin/tenants/{id}/suspend
    API->>API: deps.get_current_superadmin (403 si no es superadmin)
    API->>DB: sp_suspender_dominio(dominio_id, superadmin_id)
    Note over DB: valida que existan el dominio y el superadmin,<br/>UPDATE estado = suspendido
    API->>DB: COMMIT
    API->>DB: SELECT del tenant actualizado
    API-->>FE: tenant con estado suspendido
    Note over API,DB: Efectos: /public/{slug} devuelve 404,<br/>el dueño no puede iniciar sesión (403),<br/>sp_crear_reservacion rechaza con -20001
```

Referencias: `routers/admin.py:66-71`, `repositories/tenant_repository.py:201-211`, `SP:110-130`, `SP:337-341`, `public.py:36-38`, `auth_service.py:91`, `:101-111`. Hallazgo importante para la defensa: `get_current_owner` solo decodifica el JWT y no consulta el estado del tenant (`deps.py:52-65`), así que un dueño que ya tenía token vigente puede seguir operando hasta que expire (60 minutos por defecto, `config.py:49`). Solo `GET /auth/me` revalida contra la base (`auth_service.py:113-126`). La parte pública sí se corta de inmediato.

---

## 4. Ciclo de vida de una reservación

Estados reales sembrados en `estados_reservaciones`: pendiente, confirmada, cancelada, completada, reagendada (`database/oracle/api-dev/02-seed.sql:111-115`; el seed agrega además filas de relleno que ningún procedimiento usa).

```mermaid
stateDiagram-v2
    [*] --> pendiente: sp_crear_reservacion
    pendiente --> confirmada: sp_confirmar_reservacion
    reagendada --> confirmada: sp_confirmar_reservacion
    pendiente --> reagendada: sp_reagendar_reservacion
    confirmada --> reagendada: sp_reagendar_reservacion
    reagendada --> reagendada: sp_reagendar_reservacion
    pendiente --> cancelada: sp_cancelar_reservacion
    confirmada --> cancelada: sp_cancelar_reservacion
    reagendada --> cancelada: sp_cancelar_reservacion
    confirmada --> completada: sp_completar_reservacion
    cancelada --> [*]
    completada --> [*]
```

| Transición | Procedimiento | Qué valida | Si no es válida |
|---|---|---|---|
| (nada) a pendiente | `sp_crear_reservacion` (`SP:292`, estado en `SP:405`) | Datos de cliente completos (`SP:323-327`), dominio existe y está activo (`SP:329-341`), servicio y localidad del dominio (`SP:343-353`), bloque del mismo dominio y localidad (`SP:383-385`), bloque libre (`SP:387-397`) | `-20005`, `-20021`, `-20001`, `-20024`, `-20025`, `-20026`, `-20040` |
| pendiente o reagendada a confirmada | `sp_confirmar_reservacion` (`SP:420`) | La reserva existe en ese dominio (`SP:428-435`); estado actual en (pendiente, reagendada) (`SP:440`) | `-20028` (404); `-20003` (400) |
| pendiente, confirmada o reagendada a reagendada | `sp_reagendar_reservacion` (`SP:487`) | Reserva del dominio (`SP:509-517`); estado distinto de cancelada y completada (`SP:522`); nuevo bloque existe, es del mismo dominio y localidad, libre (`SP:532-550`) | `-20028`; `-20003`; `-20026`; `-20042`; `-20040` |
| pendiente, confirmada o reagendada a cancelada | `sp_cancelar_reservacion` (`SP:452`) | La reserva existe (el dominio es opcional para el flujo público, `SP:464`); estado distinto de cancelada y completada (`SP:473`) | `-20028`; `-20003` |
| confirmada a completada | `sp_completar_reservacion` (`SP:573`) | Estado actual igual a confirmada (`SP:590`) | `-20028`; `-20003` |

Todas las transiciones inválidas por estado devuelven `-20003`, que `errors.py` clasifica en el rango 50001-50019 y por tanto responde **HTTP 400** (no 409) (`errors.py:48`, `:141-145`).

Notas de diseño verificables en el código:

- Una reserva que se reagenda queda en `reagendada` y puede volver a reagendarse o confirmarse. Una reserva confirmada que se reagenda pasa a `reagendada`, y hay que confirmarla de nuevo.
- Cada cambio de estado deja una fila en `registros` (`TR:43-58`, solo si el estado realmente cambia: cláusula `WHEN` en `TR:46`). La creación deja otra (`TR:22-39`).

### Ciclo del bloque de disponibilidad

```mermaid
stateDiagram-v2
    [*] --> libre: sp_crear_bloque_disponibilidad (activo=1)
    libre --> ocupado: sp_crear_reservacion (activo=0)
    libre --> ocupado: sp_reagendar_reservacion al bloque nuevo (activo=0)
    ocupado --> libre: tr_liberar_bloque_al_cancelar (activo=1)
    libre --> desactivado: DELETE /availability-blocks/{id} (activo=0)
```

| Cambio | Quién lo hace | Dónde |
|---|---|---|
| Crear bloque con `activo = 1` (valor por defecto de la columna) | `sp_crear_bloque_disponibilidad` | `SP:241-245`, `TB:310` |
| Libre a ocupado (`activo = 0`) | `sp_crear_reservacion` y `sp_reagendar_reservacion` (bloque nuevo) | `SP:413-415`, `SP:566-568` |
| Ocupado a libre (`activo = 1`) al cancelar o al dejar el bloque anterior en un reagendamiento | Trigger `tr_liberar_bloque_al_cancelar` | `TR:130-133`, `TR:136-138` |
| Desactivar por el dueño (borrado lógico) | `AvailabilityRepository.deactivate`, solo si no tiene reserva activa | `repositories/availability_repository.py:131-146`, `services/availability_service.py:44-55` |

Advertencia técnica: "ocupado" y "desactivado por el dueño" usan el mismo valor `activo = 0`; la distinción real de "reservado" se calcula en la vista `v_estado_disponibilidad` comparando contra reservaciones no canceladas (`database/oracle/api-dev/04-vistas.sql:112-134`). Además, el procedimiento rechaza un bloque con `activo = 0` como "ocupado" (`SP:387`), por lo que un bloque desactivado por el dueño no puede reservarse aunque el mensaje diga "ocupado".

---

## 5. Transacciones

### 5.1 Dónde empieza y dónde termina

La base se maneja con **autocommit apagado**: en SQL Server `pyodbc.connect(..., autocommit=False)` (`db.py:195`); en Oracle el pool entrega conexiones de `oracledb`, que por defecto no hacen autocommit (comportamiento del driver; no se activa en ninguna parte del código). Se abre una conexión por request mediante la dependencia `get_db` (`deps.py:30-34`, `db.py:211-217`) y se cierra al terminar la petición.

La transacción empieza implícitamente con la primera sentencia DML y termina en el commit o rollback que ejecuta `db.py`:

- `exec_sp` y `exec_sp_output` ejecutan el procedimiento, hacen `conn.commit()` si todo salió bien (`db.py:252`, `:301`) y `conn.rollback()` ante cualquier excepción (`db.py:256`, `:305`), que se vuelve a lanzar para que el manejador global la traduzca a HTTP (`main.py:66-77`).
- Los procedimientos de Oracle **no tienen COMMIT ni ROLLBACK** (`SP:3`). La API controla la transacción. En SQL Server, en cambio, `sp_crear_reservacion` y `sp_reagendar_reservacion` abren su propia transacción con `BEGIN TRAN` ... `COMMIT TRAN`, `SET XACT_ABORT ON` y `ROLLBACK` + `THROW` en el `CATCH` (`SS-SP:344`, `:351`, `:432`, `:435-437`; `:526`, `:529`, `:593`, `:596-598`).
- `execute()` e `insert_returning_id()` **no** hacen commit (`db.py:341-343`, `:360-363`); los repositorios que las usan hacen `commit`/`rollback` por su cuenta (por ejemplo `availability_repository.py:143-145`).
- Matiz importante para la defensa: el commit es **por llamada a procedimiento**, no por request HTTP. Para el flujo crítico (crear, reagendar, cancelar, confirmar, completar) cada request hace una sola llamada, así que coinciden. Pero `register_owner` hace dos llamadas con dos commits (`auth_service.py:128` en adelante).
- Si la conexión se cierra sin commit, la transacción pendiente se revierte (`db.py:217`; comportamiento estándar del driver).

### 5.2 Atomicidad: qué entra o sale junto

Dentro de una sola transacción de `sp_crear_reservacion` ocurren:

1. Si el cliente es nuevo: inserción en `clientes`, `clientes_correos` y `clientes_telefonos` (`SP:361-370`, `SP:280-287`).
2. `INSERT` en `reservaciones` (`SP:399-407`).
3. Por trigger `AFTER INSERT ... FOR EACH ROW`, `INSERT` en `codigos_de_rastreos` (`TR:9-18`) y en `registros` (`TR:22-39`).
4. `UPDATE` del bloque a `activo = 0` (`SP:413-415`).
5. Disparo del compound trigger anti doble reserva (`TR:80-109`).

Los pasos 1 al 5 se confirman o se descartan **juntos**. Casos de falla y su efecto:

| Falla a la mitad | Qué pasa |
|---|---|
| El bloque ya estaba ocupado (`-20040`, `SP:387-397`) | Se revierte todo, incluido el cliente nuevo insertado antes (`SP:361-370`); la reserva no existe y no hay código de rastreo huérfano. |
| El trigger del código de rastreo falla (por ejemplo, choque con `uq_codigos_de_rastreos_codigo_rastreo`, `TB:368`) | La excepción sube por el `INSERT` de la reservación, el procedimiento termina con error y la API hace rollback. No queda reserva sin código ni bloque ocupado sin reserva. |
| Falla el `UPDATE` del bloque, o cae la conexión antes del commit | Rollback: el bloque sigue libre y la reserva no existe. |
| El compound trigger detecta duplicado (`-20043`, `TR:104`) | Se aborta la sentencia y la API revierte. |

En Oracle, una excepción no manejada en el bloque PL/SQL deshace los cambios de esa llamada (rollback a nivel de sentencia) y el `conn.rollback()` posterior limpia cualquier otra cosa pendiente de la transacción. Un código de rastreo se genera como `CITARI-` más 6 caracteres de un alfabeto de 32 símbolos sin ambiguos, derivados de `SYS_GUID()` (`FN:8-23`, `TR:13-17`); la unicidad la garantiza la restricción, y una colisión (probabilidad baja, teórica) fallaría como ORA-00001, que la API traduce a 409 genérico (`errors.py:167-168`).

### 5.3 Nivel de aislamiento

El código **no** cambia el nivel de aislamiento en ninguna parte (no hay `SET TRANSACTION ISOLATION LEVEL` ni `ALTER SESSION` de aislamiento; `db.py:158-161` solo fija esquema y zona horaria). Por tanto rige el valor por defecto de cada motor, que es READ COMMITTED en ambos. Significa cosas distintas:

| | Oracle (READ COMMITTED) | SQL Server (READ COMMITTED) |
|---|---|---|
| Lecturas | Consistencia por sentencia con versiones (MVCC): un `SELECT` ve los datos confirmados al momento en que empezó esa sentencia y **nunca bloquea** ni es bloqueado por escrituras. | Por defecto lecturas con bloqueos compartidos que se sueltan al terminar la sentencia; una lectura puede esperar a un escritor. (No se verificó si la base tiene activado `READ_COMMITTED_SNAPSHOT`; ninguno de los scripts del repo lo configura.) |
| Efecto en esta aplicación | Dos clientes pueden leer a la vez `activo = 1` del mismo bloque. Con solo READ COMMITTED eso sería una carrera clásica. | Igual. |
| Cómo se evita | `SELECT ... FOR UPDATE` serializa a los escritores del mismo bloque (sección 6). | `UPDLOCK, HOLDLOCK` dentro de `BEGIN TRAN` (sección 6). |

Idea clave: READ COMMITTED evita lecturas sucias, pero no evita que dos transacciones tomen la misma decisión sobre un dato que ninguna ha escrito todavía. Por eso hay que bloquear explícitamente antes de decidir.

### 5.4 Limitaciones honestas

- Los procedimientos de estado (`confirmar`, `cancelar`, `completar`, `reagendar`) leen el estado de la reserva con un `SELECT` simple, sin `FOR UPDATE` sobre esa fila (`SP:429-431`, `SP:461-464`, `SP:510-513`, `SP:581-583`). Si un dueño confirma mientras el cliente cancela la misma reserva, la segunda sentencia `UPDATE` espera, y al liberarse sobrescribe el estado porque el `UPDATE` no repite la condición de estado. Es un riesgo teórico de actualización perdida; no está cubierto por pruebas del repo. Mitigación posible: `SELECT ... FOR UPDATE` sobre la reserva o agregar `AND estado_reservacion_id = v_estado_actual_id` al `UPDATE` y verificar `SQL%ROWCOUNT`.
- Los registros auxiliares (`registros`) forman parte de la misma transacción, así que se pierden si hay rollback. Es correcto para auditoría de cambios confirmados, pero no deja huella de los intentos fallidos.

---

## 6. Locks y concurrencia

### 6.1 El problema

Dos clientes, A y B, abren el mismo turno libre y pulsan "Reservar" casi al mismo tiempo. Si el sistema solo hiciera "leo si está libre, luego inserto", ambos leerían "libre" y ambos insertarían: dos reservas en el mismo turno. Hay **tres capas de defensa**, de la más preventiva a la red de seguridad.

### 6.2 Capa 1: lock pesimista de fila sobre el bloque

**Oracle** (`SP:317-321` declara el cursor, `SP:373-377` lo abre):

```sql
CURSOR c_bloque IS
    SELECT activo, dominio_id, localidad_id, fecha_inicio, fecha_final
      FROM bloques_de_disponibilidad
     WHERE bloque_disponibilidad_id = p_bloque_disponibilidad_id
       FOR UPDATE;
...
OPEN c_bloque;
FETCH c_bloque INTO ...
```

**SQL Server** (`SS-SP:393-399`):

```sql
FROM bloques_de_disponibilidad WITH (UPDLOCK, HOLDLOCK)
WHERE bloque_disponibilidad_id = @bloque_disponibilidad_id;
```

| Aspecto | Oracle `FOR UPDATE` | SQL Server `UPDLOCK, HOLDLOCK` |
|---|---|---|
| Qué bloquea | La fila del bloque (lock de fila TX; además un lock de tabla TM en modo fila-exclusiva que no impide que otros trabajen en otras filas). Se toma al abrir el cursor (`SP:373`). | Lock de actualización (U) sobre la fila/llave del bloque; `HOLDLOCK` equivale a SERIALIZABLE para esa tabla y mantiene el lock (y bloqueo de rangos) hasta el fin de la transacción. |
| Quién espera | Otra sesión que ejecute `FOR UPDATE` o un `UPDATE` sobre la misma fila. Las lecturas simples **no** esperan. | Otra sesión que pida U o X sobre la misma fila/rango. U es compatible con lectores compartidos, pero no con otro U. |
| Cuándo se libera | Al `COMMIT` o `ROLLBACK` de la transacción, es decir, cuando `db.py` ejecuta `conn.commit()` o `conn.rollback()` (`db.py:301`, `:305`). Cerrar el cursor **no** libera el lock (`SP:377` cierra el cursor y el lock sigue). | Al `COMMIT TRAN` o `ROLLBACK TRAN` del propio procedimiento (`SS-SP:432`, `:436`). |
| Qué ve el que espera | Cuando A confirma, la sentencia de B se **reinicia** y lee la versión confirmada: `activo = 0`. | B lee el valor confirmado de A: `activo = 0`. |

Por qué funciona: la decisión "¿está libre?" se toma **después** de adquirir el lock y sobre el dato más reciente. Solo una transacción a la vez puede estar entre el `OPEN` y el `COMMIT` para ese bloque. Notas:

- El `FOR UPDATE` no lleva `NOWAIT` ni `WAIT n`, por lo que B espera sin límite si A nunca termina. Es una decisión de simplicidad; un tiempo máximo (`FOR UPDATE WAIT 5` con ORA-30006) sería una mejora. Como el pool de Oracle tiene como máximo 5 conexiones por defecto (`config.py:36`), una transacción colgada podría agotar el pool.
- En `sp_crear_reservacion`, el lock se toma **después** de validar dominio, servicio, localidad y cliente (`SP:329-371`), de modo que las validaciones baratas ocurren antes y el lock se mantiene el menor tiempo posible hasta el commit.

### 6.3 Capa 2: índice único sobre `reservaciones.bloque_disponibilidad_id`

| Motor | Definición | Por qué así |
|---|---|---|
| Oracle | `CREATE UNIQUE INDEX ux_reservaciones_bloque ON reservaciones(bloque_disponibilidad_id)` (`TB:354`) | Un índice B-tree de una sola columna **no indexa filas cuya llave es completamente NULL**; por eso varias reservas con `bloque_disponibilidad_id = NULL` (canceladas) no chocan entre sí. No se necesita filtro. |
| SQL Server | `CREATE UNIQUE INDEX ux_reservaciones_bloque ... WHERE bloque_disponibilidad_id IS NOT NULL` (`database/sqlserver-legacy/02-create-tables.sql:285-287`) | SQL Server sí trata NULL como un valor y permitiría un solo NULL en un índice único; se necesita el **índice filtrado** para permitir muchos NULL. |

Esto funciona porque al cancelar, el trigger pone `bloque_disponibilidad_id = NULL` (sección 6.7), de modo que solo las reservas vivas (pendiente, confirmada, reagendada, completada) ocupan una entrada de índice. Una reserva completada conserva su bloque (el trigger solo lo suelta al cancelar o reagendar).

Qué pasa si se viola: Oracle lanza ORA-00001 (`DUP_VAL_ON_INDEX`). El procedimiento lo captura y lo convierte en un error de dominio:

```sql
EXCEPTION
    WHEN DUP_VAL_ON_INDEX THEN
        RAISE_APPLICATION_ERROR(-20040, 'Ya existe una reservacion activa para este bloque de disponibilidad.');
```

(`SP:408-411` para crear; `SP:561-564` para reagendar, donde también se traduce a `-20040`). Si algún camino dejara pasar el ORA-00001 crudo, `errors.py` también lo trata como 409 (`errors.py:167-168`).

La clave extra: con el índice, si dos transacciones llegan a insertar sin lock, la segunda queda esperando en el `INSERT` a que la primera confirme o revierta, y al confirmar la primera, falla con ORA-00001. El índice convierte una decisión de aplicación en una garantía física de la base.

### 6.4 Capa 3: compound trigger anti doble reserva (red de seguridad)

`tr_prevenir_doble_reservacion` (`TR:80-109`): al terminar cada sentencia `INSERT` o `UPDATE` sobre `reservaciones`, cuenta cuántas reservaciones no canceladas apuntan a cada bloque tocado y, si hay más de una, lanza `-20043` (`TR:96-106`).

**Por qué debe ser un compound trigger.** Un trigger de fila (`FOR EACH ROW`) que consulte `reservaciones`, la misma tabla que lo disparó, provoca **ORA-04091 (tabla mutante)**: Oracle no permite leer una tabla que está siendo modificada por la sentencia en curso desde un trigger de fila. La solución del compound trigger es dividir el trabajo:

- `AFTER EACH ROW` solo **recuerda** el `bloque_disponibilidad_id` de la fila en una colección PL/SQL (`TR:86-91`). No consulta la tabla.
- `AFTER STATEMENT` ya corre cuando la sentencia terminó y la tabla deja de estar mutante; ahí sí se hace el `SELECT COUNT(*)` (`TR:93-108`).

SQL Server resuelve lo mismo con un trigger por sentencia que usa la pseudo-tabla `inserted`, con `ROLLBACK TRAN` + `THROW 50043` (`SS-TR:202-225`).

**Su alcance real (importante).** Este trigger **no** protege contra la carrera por sí mismo. Con READ COMMITTED, la sesión de A no ve el `INSERT` sin confirmar de B y viceversa, de modo que cada una contaría 1 y pasaría. El propio comentario del trigger de SQL Server lo aclara: es una red de seguridad para `INSERT`/`UPDATE` directos que se salten los procedimientos, o si el índice único se eliminara por error (`SS-TR:190-200`, `TR:5-6`). La protección real contra la carrera la dan las capas 1 y 2.

### 6.5 La carrera, paso a paso

```mermaid
sequenceDiagram
    autonumber
    actor A as Cliente A
    actor B as Cliente B
    participant API as FastAPI
    participant SA as Sesión BD A
    participant SB as Sesión BD B

    A->>API: POST /public/{slug}/bookings (bloque 77)
    B->>API: POST /public/{slug}/bookings (bloque 77)
    API->>SA: BEGIN sp_crear_reservacion(bloque 77)
    API->>SB: BEGIN sp_crear_reservacion(bloque 77)
    SA->>SA: validaciones, OPEN c_bloque FOR UPDATE
    Note over SA: Lock de la fila del bloque 77, activo=1
    SB->>SB: validaciones, OPEN c_bloque FOR UPDATE
    Note over SB: ESPERA (enq: TX - row lock contention)
    SA->>SA: INSERT reservacion, triggers (rastreo, auditoría, anti doble)
    SA->>SA: UPDATE bloque 77 activo=0
    SA->>API: fin del procedimiento
    API->>SA: COMMIT
    Note over SA,SB: Se libera el lock
    API-->>A: 201 con codigoRastreo
    SB->>SB: se reinicia el SELECT, lee activo=0 confirmado
    SB->>SB: RAISE_APPLICATION_ERROR -20040
    SB->>API: ORA-20040: El bloque de disponibilidad ya esta ocupado.
    API->>SB: ROLLBACK
    API-->>B: 409 Conflict, detail legible
```

Cómo viaja el error de B hasta la pantalla:

1. `RAISE_APPLICATION_ERROR(-20040, ...)` (`SP:387-389`) sale como `oracledb.DatabaseError` desde `cursor.execute` en `exec_sp_output` (`db.py:285`).
2. `exec_sp_output` hace `conn.rollback()` y re-lanza (`db.py:304-307`).
3. El manejador `oracle_error_handler` obtiene el código y el mensaje y llama a `domain_error_from_oracle` (`main.py:66-77`).
4. `oracle_code_to_domain_number(20040)` devuelve 50040 (`errors.py:140-145`), que cae en `CONFLICT_RANGE` (`errors.py:50`, `:111-112`), y se construye un `ConflictError` (HTTP 409).
5. `clean_oracle_message` quita el prefijo `ORA-20040:` y las líneas `ORA-06512` (`errors.py:153-157`), y el cuerpo sale como `application/problem+json` con `detail: "El bloque de disponibilidad ya esta ocupado."` (`main.py:33-40`).
6. El frontend convierte la respuesta en `ApiError` (`lib/api.ts:122`) y `CustomerStep` muestra `err.detail` al cliente (`CustomerStep.tsx:81`).

Con SQL Server el flujo es idéntico, con `THROW 50040` (`SS-SP:408`) mapeado por `pyodbc_error_handler` (`main.py:82-87`, `errors.py:174-181`).

### 6.6 Qué pasaría sin cada capa

| Escenario | Resultado ante la carrera A y B |
|---|---|
| Las tres capas (diseño actual) | Una reserva (201) y un 409 con mensaje legible. B espera en el `FOR UPDATE` y falla en la verificación de `activo`. |
| Sin capa 1 (sin `FOR UPDATE`), con capas 2 y 3 | Los datos siguen íntegros: ambos pasan las verificaciones, A inserta, B queda esperando en el `INSERT` por la entrada del índice y, al confirmar A, B recibe ORA-00001, que el procedimiento traduce a `-20040` (`SP:409-410`). Cambia solo dónde se detecta y se desperdicia trabajo (cliente insertado, etc.) antes de revertir. |
| Sin capa 2 (sin índice), con capas 1 y 3 | Sigue correcto para todo lo que pase por los procedimientos, porque el lock serializa. Pero cualquier `INSERT` directo, un procedimiento mal escrito o un script de carga puede duplicar un bloque sin que la base lo impida; el trigger solo lo detectaría si las filas ya estuvieran confirmadas. |
| Sin capa 3 (sin trigger), con capas 1 y 2 | Sin cambios visibles en operación normal. Se pierde solo la defensa en profundidad si alguien elimina el índice o evita los procedimientos. |
| Sin capas 1 y 2 (solo capa 3) | **Doble reserva.** Cada sesión cuenta solo lo que ve confirmado más lo suyo; ninguna ve el `INSERT` sin confirmar de la otra, así que el trigger no detecta nada. Dos reservas en el mismo bloque. |
| Sin ninguna | Doble reserva garantizada. |

### 6.7 Reagendar

`sp_reagendar_reservacion` (`SP:487-569`) bloquea el **bloque nuevo** con `FOR UPDATE` (`SP:503-507`, abierto en `SP:526`), valida que esté libre (`SP:540-550`) y luego:

1. Actualiza la reserva al bloque nuevo y al estado `reagendada` (`SP:553-564`).
2. Ese `UPDATE` dispara `tr_liberar_bloque_al_cancelar` (BEFORE UPDATE de fila), que detecta que el bloque cambió y reactiva el **bloque anterior**: `activo = 1` (`TR:134-139`).
3. El procedimiento marca el bloque nuevo como `activo = 0` (`SP:566-568`).

El bloque anterior queda bloqueado por la transacción en el momento en que el trigger lo actualiza (lock implícito de fila del `UPDATE`), sin necesidad de `FOR UPDATE` explícito, y se libera junto con el nuevo al commit. En SQL Server el equivalente es `UPDLOCK, HOLDLOCK` sobre el bloque nuevo (`SS-SP:557-558`) y el trigger de liberación (`SS-TR:257-319`).

**Interbloqueo (deadlock): análisis.** El orden de bloqueo es: primero el bloque nuevo (`FOR UPDATE`), después el bloque anterior (por el trigger). Un ciclo necesitaría dos reagendamientos cruzados: R1 mueve del bloque X al Y y R2 mueve del Y al X. Pero para llegar al trigger, cada procedimiento exige primero que su bloque nuevo esté libre (`activo = 1`, `SP:540`). El bloque Y está ocupado por R2 (`activo = 0`), así que R1 falla con `-20042` antes de tocar el bloque anterior, y lo mismo R2. Todo bloque que sea "anterior" de alguien está ocupado, y todo bloque que se pueda tomar como "nuevo" está libre; por eso, en el caso normal, **no hay ciclo**. Cada transacción retiene a lo sumo el bloque nuevo y luego pide uno que, por construcción, nadie más retiene en estado libre. El riesgo teórico residual es de tipo mixto (por ejemplo, la carrera sobre el estado de la misma reserva descrita en 5.4), que no forma un ciclo de dos bloques pero sí una espera sobre la fila de la reserva; no se encontró un ciclo probado. Si en el futuro se agregaran operaciones que bloqueen dos bloques de forma arbitraria, la mitigación estándar sería bloquear siempre en orden ascendente de `bloque_disponibilidad_id`. Oracle detectaría un ciclo como ORA-00060 y revertiría una de las sentencias; esa excepción caería en `InternalError` (500) porque no es un código de dominio (`errors.py:171`). No hay prueba de este caso en el repositorio.

### 6.8 Cancelar

`sp_cancelar_reservacion` (`SP:452-483`) valida el estado (`SP:473`) y solo hace `UPDATE reservaciones SET estado = cancelada`. La liberación la hace el trigger `tr_liberar_bloque_al_cancelar` (BEFORE UPDATE FOR EACH ROW, `TR:115-140`):

```sql
IF :NEW.estado_reservacion_id = v_cancelada_id
   AND :OLD.estado_reservacion_id <> v_cancelada_id THEN
    UPDATE bloques_de_disponibilidad SET activo = 1 ... WHERE bloque_disponibilidad_id = :OLD.bloque_disponibilidad_id;
    :NEW.bloque_disponibilidad_id := NULL;
```

(`TR:128-133`). Dos efectos:

- El bloque vuelve a `activo = 1` y queda disponible.
- La reserva suelta el bloque (`bloque_disponibilidad_id = NULL`). Así libera su entrada en el índice único (capa 2), no cuenta para el trigger anti doble reserva (capa 3) y otro cliente puede tomar el turno de inmediato, mientras que la reserva cancelada conserva su historial en `fecha_inicio` y `fecha_final`. La clave `ON DELETE SET NULL` (`TB:342`) es coherente con este modelo de "reserva sin bloque".

**Por qué no hay tabla mutante.** El trigger es de fila, pero solo usa los valores `:OLD` y `:NEW` y actualiza **otra** tabla (`bloques_de_disponibilidad`); nunca consulta `reservaciones`. La regla de Oracle (ORA-04091) solo se viola cuando un trigger de fila lee la tabla que lo disparó. Como la liberación se resuelve con `:OLD`/`:NEW` y poniendo `:NEW.bloque_disponibilidad_id := NULL` (una asignación en un trigger BEFORE, que está permitida), no hace falta compound trigger aquí; sí hace falta en el anti doble reserva, que necesita contar filas de su propia tabla (6.4). Un detalle de implementación: al ser BEFORE, el `UPDATE` de la reserva ya se escribe con el bloque en NULL, evitando incluso que el compound trigger vea la reserva cancelada atada al bloque.

---

## 7. Seguridad de la aplicación en este flujo

**Aislamiento multi-tenant.**

- El `dominio_id` de las rutas del dueño **nunca** viene del request: sale del claim `tenantId` del JWT (`deps.py:12-14`, `:52-65`; ejemplos en `routers/bookings.py:38`, `:55`).
- Cada consulta del repositorio lleva `dominio_id = ?` (`booking_repository.py:170`, `:187`; `availability_repository.py:139-140`).
- Los procedimientos validan pertenencia en la propia base: servicio, localidad y cliente deben ser del dominio (`SP:343-360`); el bloque debe coincidir en dominio y localidad (`SP:383-385`); `confirmar`, `completar` y `reagendar` filtran por `dominio_id` (`SP:429-431`, `SP:581-583`, `SP:509-513`). Por eso un dueño no puede operar el bloque o la reserva de otro tenant aunque conozca el id: recibe 404 (`-20028`, `-20026`) o 400.
- El flujo público por código de rastreo resuelve el `dominio_id` desde la propia reserva, no desde el cliente (`booking_service.py:154`, `:162-166`).
- Existe una prueba E2E dedicada: `tests/e2e/test_api_tenant_isolation.py`.

**Autenticación y roles.**

- JWT HS256 con claims `sub`, `role`, `iat`, `exp` y, solo para dueños, `tenantId` (`security.py:40-59`); expira en 60 minutos por defecto (`config.py:49`). El secreto por defecto es `change-me` (`config.py:47`) y debe sobrescribirse en despliegue.
- Las guardas `CurrentOwner` (403 si el rol no es owner, 401 si falta `tenantId`) y `CurrentSuperadmin` están en `deps.py:52-76`.
- Contraseñas con **bcrypt** directo, con sal aleatoria por contraseña (`security.py:29-37`); en el login se compara con `bcrypt.checkpw` y se exige cuenta activa (`auth_service.py:96-99`). El dueño además necesita que su tenant esté activo según `fn_dominio_activo` (`auth_service.py:101-111`, `FN:27-39`).
- El cierre de sesión es solo del lado del cliente: no hay lista de revocación (`routers/auth.py:80-85`).
- El código de rastreo actúa como credencial del cliente final: 32 símbolos por 6 posiciones (cerca de mil millones de combinaciones), vigencia de 30 días. En el código revisado no se encontró limitación de intentos (rate limiting); no se verificó a nivel de infraestructura.

**Conexión a Autonomous Database (wallet).** Con `ORACLE_WALLET_DIR` definido, la API entrega al driver `config_dir` y `wallet_location` con el wallet descargado de OCI (que contiene `tnsnames.ora` y el material criptográfico) y, si hace falta, `wallet_password` (`db.py:172-176`). `ORACLE_DSN` es el alias de `tnsnames.ora` (`config.py:25-28`). El wallet se monta de solo lectura en el contenedor (`docker-compose.adb.yml`, volumen `./.secrets/oracle-wallet:/app/wallet:ro`) y nunca se versiona (`README.md:58`). Con el wallet, el cliente se conecta por TLS con certificados (mTLS en la modalidad por defecto de Autonomous Database); si la instancia exige mTLS o permite TLS simple es una configuración de la instancia en OCI, que no se puede confirmar desde el código. La contraseña de la base viaja por variable de entorno (`ORACLE_PASSWORD`).

---

## 8. Mapeo de errores

Regla general (`errors.py:48-50`): dominio 50001-50019 es HTTP 400, 50020-50039 es 404, 50040-50059 es 409. En Oracle el código es `-(20000 + n - 50000)` (`SP:5`, `errors.py:140-150`).

| Dominio | ORA | HTTP | Mensaje | Dónde se lanza |
|---|---|---|---|---|
| 50001 | -20001 | 400 | El dominio no se encuentra activo. | `SP:340` |
| 50002 | -20002 | 400 | El slug ya esta en uso por otro dominio. | `SP:32`, `SP:50` |
| 50003 | -20003 | 400 | El estado actual de la reservacion no permite (confirmarla, cancelarla, reagendarla, completarla). | `SP:441`, `SP:474`, `SP:523`, `SP:591` |
| 50004 | -20004 | 400 | La fecha de inicio del bloque debe ser anterior a la fecha final. | `SP:229` |
| 50005 | -20005 | 400 | Debe proporcionar cliente_id o los datos completos del cliente. | `SP:326` |
| 50020 | -20020 | 404 | El tipo de negocio especificado no existe. | `SP:27` |
| 50021 | -20021 | 404 | El dominio especificado no existe. | `SP:69`, `SP:94`, `SP:219`, `SP:264`, `SP:334` |
| 50022 | -20022 | 404 | El superadmin especificado no existe. | `SP:99`, `SP:123` |
| 50023 | -20023 | 404 | La categoria no existe o no pertenece al dominio. | `SP:154`, `SP:189` |
| 50024 | -20024 | 404 | El servicio no existe o no pertenece al dominio. | `SP:182`, `SP:346` |
| 50025 | -20025 | 404 | La localidad no existe o no pertenece al dominio. | `SP:225`, `SP:352` |
| 50026 | -20026 | 404 | El bloque (o nuevo bloque) no existe o no pertenece al dominio o localidad. | `SP:380`, `SP:384`, `SP:533`, `SP:537` |
| 50027 | -20027 | 404 | El cliente no existe o no pertenece al dominio. | `SP:359` |
| 50028 | -20028 | 404 | La reservacion no existe o no pertenece al dominio. | `SP:434`, `SP:467`, `SP:516`, `SP:586` |
| 50040 | -20040 | 409 | El bloque de disponibilidad ya esta ocupado. / Ya existe una reservacion activa para este bloque. | `SP:388`, `SP:396`, `SP:410`, `SP:563` |
| 50041 | -20041 | 409 | El bloque se solapa con un bloque activo existente en la misma localidad. | `SP:238` |
| 50042 | -20042 | 409 | El nuevo bloque de disponibilidad ya esta ocupado. | `SP:541`, `SP:549` |
| 50043 | -20043 | 409 | Conflicto: mas de una reservacion no cancelada apunta al mismo bloque de disponibilidad. | `TR:104` |
| (nativo) | ORA-00001 | 409 | Violación de restricción única, mensaje del motor limpiado. | `errors.py:167-168` |
| (nativo) | ORA-02291 | 400 | Llave foránea inexistente. | `errors.py:169-170` |
| (otros) | cualquier otro | 500 | Error interno. | `errors.py:171` |

Errores que genera la API sin pasar por SQL:

| Caso | HTTP | Mensaje | Dónde |
|---|---|---|---|
| Turno de la reserva en el pasado | 400 | El turno seleccionado ya pasó. | `booking_service.py:105` |
| Crear turno en el pasado | 400 | No se pueden crear turnos en el pasado. | `availability_service.py:20` |
| Dominio inexistente o inactivo en la ruta pública | 404 | Dominio '{slug}' no encontrado o inactivo. | `public.py:38` |
| Código de rastreo inexistente, inactivo o vencido | 404 | Codigo de rastreo '...' no encontrado. | `booking_service.py:188`, `:194` |
| Eliminar un bloque con reserva activa | 409 | El bloque N tiene una reservacion activa y no puede eliminarse. | `availability_service.py:52-54` |
| Credenciales inválidas | 401 | (detalle genérico) | `auth_service.py:87-88` |
| Tenant no activo al hacer login | 403 | El dominio de este negocio esta en estado ... | `auth_service.py:101-111` |
| Rol incorrecto | 403 | owner role required / superadmin role required | `deps.py:59`, `:74-75` |
| Token ausente o inválido | 401 | missing bearer token / token expired | `deps.py:41-49` |

El cuerpo siempre es RFC 7807 (`type`, `title`, `status`, `detail`, `traceId`) (`main.py:33-40`, `errors.py:87-102`). Las pruebas E2E correspondientes están en `tests/e2e/test_api_errors_rfc7807.py`.

---

## 9. Cómo demostrarlo en vivo (guion de 10 minutos)

Prerrequisitos: la API apuntando a Oracle (`DB_DIALECT=oracle`) con el esquema cargado (`database/oracle/api-dev/README.md`), el frontend corriendo y SQL Developer abierto con **tres hojas de trabajo no compartidas** (Ctrl+Shift+N, para que cada una sea una sesión distinta) conectadas al esquema de la aplicación. En el repo el esquema se llama `CITARI` (`config.py:29`, `:34`); si la conexión de la demo se llama `CITARI_DEV`, es la misma base con otro nombre de conexión (el nombre `CITARI_DEV` no aparece en el repositorio, por lo que no se pudo confirmar). Las consultas de monitoreo sobre `v$session`, `v$lock` y `dba_waiters` requieren privilegios de catálogo: en Autonomous Database usar el usuario `ADMIN`; en el contenedor local, `SYSTEM` sobre `FREEPDB1`.

### 9.1 Guion

| Minuto | Paso | Qué mostrar |
|---|---|---|
| 0 a 1 | Arquitectura | Diagrama de la sección 2: tres capas y base dual. Decir que la regla de negocio vive en la base. |
| 1 a 2 | Superadmin | `/admin/login`, activar un tenant pendiente, señalar el estado. Mencionar `sp_activar_dominio`. |
| 2 a 3 | Dueño | `/login`, `/availability`, generar turnos para mañana. Mostrar que un turno solapado se rechaza con 409 (`-20041`). |
| 3 a 4 | Cliente | `/book/barberia-el-colocho`: servicio, fecha, hora, datos; llegar a la confirmación y copiar el código `CITARI-XXXXXX`. |
| 4 a 5 | Rastreo | `/track/{código}`: ver estado, **cancelar** y mostrar que el turno vuelve a aparecer disponible (trigger de liberación). Reservar de nuevo. |
| 5 a 8 | La carrera | Sección 9.2: dos ventanas, una mantiene el lock, la otra espera, y se ve en `v$session`. |
| 8 a 9 | El resultado | Consulta 3 y mensaje 409 legible. Explicar las tres capas. |
| 9 a 10 | Prueba automática | Sección 9.3: Playwright `05-concurrencia.spec.ts`. Cerrar con las preguntas de la sección 10. |

### 9.2 Las dos ventanas y las 3 consultas

Primero, elegir un bloque libre (cualquier hoja):

```sql
SELECT bloque_id, localidad_id, fecha_inicio
  FROM v_estado_disponibilidad
 WHERE dominio_id = 1 AND bloque_activo = 1 AND reservado = 0
   AND fecha_inicio > SYSTIMESTAMP
 ORDER BY fecha_inicio
 FETCH FIRST 5 ROWS ONLY;
```

Anotar un `bloque_id` (en los pasos siguientes se escribe como `&bloque_id`) y su `localidad_id`. El dominio 1 es `barberia-el-colocho`, con servicio 1 y localidad 1 en el seed (`02-seed.sql:270`; `tests/e2e/test_flows_carrera.py` usa los mismos ids).

**Ventana 1: Cliente A toma el lock y NO confirma.** Ejecutar como script (F5) y no hacer commit:

```sql
SET SERVEROUTPUT ON
DECLARE
    v_reserva NUMBER;
BEGIN
    sp_crear_reservacion(
        p_dominio_id               => 1,
        p_servicio_id              => 1,
        p_localidad_id             => 1,
        p_bloque_disponibilidad_id => &bloque_id,
        p_cliente_nombre           => 'Cliente',
        p_cliente_apellido_1       => 'A',
        p_cliente_correo           => 'cliente.a@demo.local',
        p_cliente_telefono         => '88880001',
        p_reserva_id               => v_reserva);
    DBMS_OUTPUT.PUT_LINE('A: reserva ' || v_reserva || ' creada, SIN COMMIT. Lock mantenido.');
END;
/
```

Asegurarse de que SQL Developer no esté en autocommit (por defecto está apagado; el icono de commit queda activo con una transacción pendiente). Hasta aquí, la sesión A mantiene el `FOR UPDATE` del bloque (`SP:373`), la reserva insertada y el bloque en `activo = 0`, todo sin confirmar.

**Ventana 2: Cliente B intenta el mismo bloque y se queda esperando.**

```sql
SET SERVEROUTPUT ON
DECLARE
    v_reserva NUMBER;
BEGIN
    sp_crear_reservacion(
        p_dominio_id               => 1,
        p_servicio_id              => 1,
        p_localidad_id             => 1,
        p_bloque_disponibilidad_id => &bloque_id,
        p_cliente_nombre           => 'Cliente',
        p_cliente_apellido_1       => 'B',
        p_cliente_correo           => 'cliente.b@demo.local',
        p_cliente_telefono         => '88880002',
        p_reserva_id               => v_reserva);
    DBMS_OUTPUT.PUT_LINE('B: reserva ' || v_reserva || ' creada.');
    COMMIT;
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('B fallo con SQLCODE=' || SQLCODE || ': ' || SQLERRM);
        ROLLBACK;
END;
/
```

Esta ventana queda "ejecutando" sin terminar: B está bloqueado en el `OPEN c_bloque` (`SP:373`).

**Ventana 3 (monitoreo). Consulta 1: qué sesión espera a cuál.**

```sql
SELECT s.sid, s.serial#, s.username, s.status, s.event,
       s.blocking_session, s.seconds_in_wait, s.sql_id
  FROM v$session s
 WHERE s.username IS NOT NULL
   AND (s.blocking_session IS NOT NULL
        OR s.sid IN (SELECT blocking_session FROM v$session
                      WHERE blocking_session IS NOT NULL));
```

Qué se ve: la sesión de B con `event = enq: TX - row lock contention` y `blocking_session` igual al `sid` de la sesión A, y los `seconds_in_wait` creciendo.

**Consulta 2: los locks (quién tiene, quién pide).**

```sql
SELECT l.sid, s.username, l.type, l.lmode, l.request, l.block, l.ctime AS segundos
  FROM v$lock l JOIN v$session s ON s.sid = l.sid
 WHERE l.type IN ('TX', 'TM')
   AND s.username IS NOT NULL
   AND (l.block = 1 OR l.request > 0 OR l.lmode > 0)
 ORDER BY l.type, l.block DESC;
```

Qué se ve: A con `TX` en `lmode = 6` y `block = 1` (retiene y bloquea a otro); B con `TX` y `request = 6` (pide el mismo lock). Los `TM` en `lmode = 3` son los locks de tabla en modo fila-exclusiva, que no impiden que otros operen en otras filas.

**Consulta 3: la vista de bloqueos de Oracle.**

```sql
SELECT waiting_session, holding_session, lock_type, mode_held, mode_requested
  FROM dba_waiters;

SELECT * FROM dba_blockers;
```

Muestra de forma directa "B (waiting_session) espera a A (holding_session)". Después, volver a la **Ventana 1** y ejecutar `COMMIT;`: la Ventana 2 se desbloquea de inmediato e imprime `B fallo con SQLCODE=-20040: ORA-20040: El bloque de disponibilidad ya esta ocupado.` (`SP:387-389`). Para verificar el estado final, en la ventana 3:

```sql
SELECT b.bloque_disponibilidad_id, b.activo,
       (SELECT COUNT(*) FROM reservaciones r
         WHERE r.bloque_disponibilidad_id = b.bloque_disponibilidad_id) AS reservas_en_bloque
  FROM bloques_de_disponibilidad b
 WHERE b.bloque_disponibilidad_id = &bloque_id;
```

Resultado esperado: `activo = 0` y `reservas_en_bloque = 1`. Si en lugar del commit se ejecuta `ROLLBACK;` en la ventana 1, B **sí** consigue el bloque: es la prueba de que el lock se libera con commit o rollback.

Limpieza opcional después de la demo: cancelar la reserva creada con `sp_cancelar_reservacion` para liberar el bloque (y de paso mostrar el trigger de liberación).

```sql
-- Sustituir por el reserva_id de A
BEGIN sp_cancelar_reservacion(p_reserva_id => &reserva_id, p_dominio_id => 1); COMMIT; END;
/
```

### 9.3 Pruebas automáticas

- **UI con Playwright** (prueba de la carrera de extremo a extremo): [`tests/ui-e2e/05-concurrencia.spec.ts`](../tests/ui-e2e/05-concurrencia.spec.ts). Otro agente la está escribiendo en paralelo; en el momento de redactar este documento el directorio `tests/ui-e2e` aún no existía en el repo, así que el enlace y el comando exacto deben confirmarse al integrarlo. Comando previsto: desde `tests/ui-e2e`, `npm install` y luego `npx playwright test` (o `npx playwright test 05-concurrencia.spec.ts` para solo la carrera), con el stack levantado.
- **API con pytest** (existe hoy): `tests/e2e/test_flows_carrera.py` dispara dos `POST /public/{slug}/bookings` simultáneos con `threading.Barrier`, cinco iteraciones, y exige exactamente un 201 y un 409 en cada una. Se ejecuta con `make test-e2e` con el stack arriba (`Makefile`, target `test-e2e`). El archivo y el `Makefile` están escritos para el stack de SQL Server; para Oracle hay que levantar el compose de Oracle (`docker-compose.oracle.yml`) y apuntar la prueba a esa API.

---

## 10. Preguntas probables del profesor

**1. ¿Por qué usan `SELECT ... FOR UPDATE` si ya hay un índice único?**
El índice es la garantía final, pero detecta el conflicto tarde (al insertar) y obliga a revertir trabajo ya hecho. El `FOR UPDATE` serializa antes de decidir, así que el segundo cliente recibe un mensaje claro y barato. Con ambos hay prevención y garantía física.

**2. ¿Qué evita que dos clientes reserven el mismo turno?**
Tres capas: lock de fila sobre el bloque (`SP:317-321`, `:373`), índice único sobre `bloque_disponibilidad_id` (`TB:354`) y el compound trigger (`TR:80-109`). La protección contra la carrera la dan las dos primeras; el trigger es red de seguridad frente a accesos que se salten los procedimientos.

**3. ¿Por qué un compound trigger y no un trigger normal?**
Un trigger de fila que consulta su propia tabla produce ORA-04091 (tabla mutante). El compound trigger recolecta los ids por fila y hace la consulta en `AFTER STATEMENT`, cuando la tabla ya no está mutante (`TR:86-108`).

**4. ¿Qué nivel de aislamiento usan y es suficiente?**
El predeterminado, READ COMMITTED, en Oracle y en SQL Server; el código no lo cambia. No basta por sí solo, porque dos transacciones pueden leer `activo = 1` a la vez. Se complementa con bloqueo explícito de la fila (`FOR UPDATE` en Oracle, `UPDLOCK, HOLDLOCK` en SQL Server). Subir a SERIALIZABLE sería más costoso y en Oracle produciría ORA-08177 que habría que reintentar.

**5. ¿Quién hace COMMIT y por qué no lo hacen los procedimientos de Oracle?**
La API, en `exec_sp` y `exec_sp_output` (`db.py:252`, `:301`). Los procedimientos no confirman (`SP:3`) para que quien los llama decida el límite de la transacción y para que el rollback ante un error deshaga todo, incluidos los efectos de los triggers. En la versión de SQL Server sí abren su propia transacción (`SS-SP:351`).

**6. ¿Qué pasa si falla algo a la mitad de una reserva?**
Rollback completo: ni reserva, ni código de rastreo, ni auditoría, ni bloque ocupado, ni cliente nuevo. Son partes de la misma transacción (sección 5.2).

**7. ¿Por qué el índice único es normal en Oracle y filtrado en SQL Server?**
Oracle no indexa llaves totalmente NULL, así que muchas reservas canceladas con `bloque = NULL` no chocan. SQL Server sí indexa NULL y solo admitiría uno, por lo que usa `WHERE bloque_disponibilidad_id IS NOT NULL` (`SS`: `02-create-tables.sql:285-287`).

**8. ¿Puede haber deadlock al reagendar?**
En el flujo normal no: el procedimiento exige que el bloque nuevo esté libre antes de tocar el anterior, y todo bloque "anterior" está ocupado, por lo que un cruce de dos reagendamientos falla con `-20042` en vez de esperarse en círculo (sección 6.7). Si apareciera, Oracle lo resolvería con ORA-00060 y la mitigación sería bloquear siempre en orden ascendente de id. Hay un riesgo distinto, más probable en teoría: confirmar y cancelar la misma reserva a la vez no bloquean la fila antes de leer el estado (sección 5.4).

**9 (extra). ¿Cómo aísla a los tenants?**
`dominio_id` viene del JWT, nunca del request, y se repite en cada consulta y en cada procedimiento (sección 7).
