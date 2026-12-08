# Runbook: infraestructura Oracle ADB `citarioracle`

Guía operativa para levantar Citari en local contra la instancia Oracle Autonomous Transaction Processing (ATP) `citarioracle`. Cubre preparación de secretos, carga del esquema, arranque de la aplicación, testing, rotación de wallet y problemas comunes.

## 1. Objetivo y arquitectura de conexión

El objetivo es que el desarrollo local use la base real en OCI, sin base Oracle local. Docker levanta solo la capa de aplicación (web y api) y un contenedor de SQLcl para tareas administrativas y de carga.

La API usa `python-oracledb` en modo thin, que no requiere Oracle Instant Client. La conexión se establece con mTLS usando el wallet descargado desde la consola de OCI. El alias de servicio para la aplicación y los scripts administrativos es `citarioracle_tp` (OLTP).

```
[Navegador]
    |  HTTP :3000
[web - Next.js 15]
    |  HTTP :8000
[api - FastAPI + python-oracledb thin]
    |  mTLS con wallet, puerto 1522
[ATP citarioracle - alias citarioracle_tp]
```

El esquema que usa la aplicación es `CITARI` y se carga desde `database/oracle/api-dev/`. El esquema oficial del curso (perfiles, roles, auditoría) vive en `database/oracle/00-admin`, `01-ddl` y `02-datos`, y está en curso; sus tareas están en `docs/oracle/tareas/`.

`DB_DIALECT` debe ser `oracle`. La API también soporta SQL Server como legacy, pero no se usa en este proyecto.

## 2. Requisitos

- Docker Desktop instalado y en ejecución.
- `make` disponible en la terminal.
- Acceso de red a la instancia ATP. La lista de control de acceso (ACL) de la base debe incluir la IP desde la que se conecta el equipo. Si no está incluida, la conexión falla con timeout o `ORA-12506`.
- El archivo ZIP del wallet de la instancia `citarioracle`, descargado con la contraseña del wallet que se definió en ese momento.
- Credenciales de `ADMIN` y `CITARI` entregadas por canal privado (ver sección 9). Nunca se obtienen desde el repositorio, issues o chats.
- Rama de trabajo activa `feature/infra-adb-citarioracle` o la rama que corresponda.

## 3. Preparar secretos

### 3.1 Descargar y descomprimir el wallet

1. En la consola de OCI, abrir Autonomous Database, después la instancia `citarioracle`.
2. Seleccionar **Database connection** y luego **Download wallet**.
3. Definir la contraseña del wallet. Se usará en `ORACLE_WALLET_PASSWORD`.
4. Crear la carpeta y descomprimir el ZIP en ella:

```bash
mkdir -p .secrets/oracle-wallet
unzip <ruta-al-zip-del-wallet> -d .secrets/oracle-wallet
```

La carpeta `.secrets/oracle-wallet/` debe contener los archivos del wallet (entre ellos `tnsnames.ora`, `sqlnet.ora` y `ewallet.pem`). Esa carpeta no se versiona.

### 3.2 Crear el archivo de variables

```bash
mkdir -p .secrets
cp .secrets.example/adb.env.example .secrets/adb.env
```

Editar `.secrets/adb.env` y llenar las variables:

| Variable | Descripción | Valor de ejemplo |
|---|---|---|
| `ORACLE_ADMIN_PASSWORD` | Contraseña de `ADMIN`. Solo la usa el loader para crear `CITARI`. | (secreta) |
| `ORACLE_USER` | Usuario de aplicación. | `CITARI` |
| `ORACLE_PASSWORD` | Contraseña de `CITARI`. | (secreta) |
| `ORACLE_DSN` | Alias del wallet para la aplicación y los scripts. | `citarioracle_tp` |
| `ORACLE_SCHEMA` | Esquema donde viven las tablas. | `CITARI` |
| `ORACLE_WALLET_PASSWORD` | Contraseña definida al descargar el wallet. `python-oracledb` thin la necesita para leer `ewallet.pem` (viene cifrado). Si nadie la recuerda, dejarla vacía y correr `make adb-wallet-pem` (ver 3.4). | (secreta u omitida) |

### 3.4 Sin contraseña del wallet: `make adb-wallet-pem`

El `.zip` trae dos formas de la misma llave: `ewallet.pem` (cifrado con la contraseña del wallet) y `cwallet.sso` (auto-login, sin contraseña; es el que usa SQLcl). `make adb-wallet-pem` lee `cwallet.sso` con `oraclepki` dentro de la imagen de SQLcl y escribe un `ewallet.pem` sin cifrar. Respalda el original como `ewallet.pem.cifrado`. La llave queda protegida igual que en `cwallet.sso`: solo por permisos de archivo, dentro de `.secrets/`, que nunca se commitea.

La contraseña de `CITARI` (`ORACLE_PASSWORD`) no hace falta pedirla a nadie: se puede generar al azar, porque `make adb-init` crea el usuario con ella.

### 3.3 Reglas de contraseñas de ADB

- Longitud de 12 a 30 caracteres.
- Al menos una mayúscula, una minúscula y un número.
- No puede contener comillas dobles (`"`).
- No puede contener el nombre del usuario al que pertenece.

Aplica a `ORACLE_ADMIN_PASSWORD` y `ORACLE_PASSWORD`. La contraseña del wallet tiene sus propias reglas; la que se definió al descargarlo es la que va en `ORACLE_WALLET_PASSWORD`.

Verificar que los secretos quedan fuera de Git:

```bash
git check-ignore -v .secrets/adb.env .secrets/oracle-wallet
```

## 4. Cargar la base

Ejecutar en este orden desde la raíz del repositorio.

### 4.1 `make adb-ping`

Prueba la conexión con SQLcl en Docker, usando el wallet y `ORACLE_DSN`. Intenta entrar como `CITARI`; si ese usuario todavía no existe, entra como `ADMIN`.

Salida esperada: una fila `OK CITARI @ <nombre de la base>` (u `OK ADMIN @ ...` antes de `adb-init`). Si aparece `ORA-` o `DPY-`, revisar la sección 8 antes de continuar.

Un `ORA-01017` en ambos intentos significa que la red, el wallet y la ACL **sí funcionan** y solo fallan las credenciales.

### 4.2 `make adb-init`

Crea el usuario `CITARI` con `ADMIN` (usando `database/oracle/api-dev/adb/00-crear-usuario-citari.sql`) y luego carga los scripts 01 a 06 de `database/oracle/api-dev/` como `CITARI`. Incluye 24 tablas, datos semilla, funciones, vistas, procedimientos y triggers.

Es idempotente, pero el script 01 borra y recrea las tablas. Ejecutarlo de nuevo elimina los datos existentes.

Salida esperada:

```
[adb] 1/2 ADMIN: usuario CITARI y privilegios
[adb] 2/2 CITARI: esquema api-dev
[adb]   01-tablas.sql
[adb]     ok (Ns)
...
[adb]   06-triggers.sql
[adb]     ok (Ns)
[adb] esquema cargado. Siguiente: make adb-check
```

El seed (`02-seed.sql`, unos 1200 INSERT) es el paso más lento porque cada sentencia viaja a OCI. Ante el primer error el loader se detiene y muestra las líneas `ORA-`/`PLS-`.

### 4.3 `make adb-check`

Verificación. Muestra el conteo por tabla y lista los objetos inválidos del esquema.

Salida esperada: 24 tablas con sus conteos (las que quedan fuera del rango 50..150 que pide el curso se marcan con `<- fuera de 50..150`), un resumen de objetos por tipo y la lista de objetos inválidos vacía.

Para inspeccionar el esquema de forma interactiva con SQL Developer, seguir [database/oracle/README-conexion.md](../database/oracle/README-conexion.md).

## 5. Levantar la aplicación

```bash
make adb-up
```

Construye e inicia los servicios `api` y `web` con `docker-compose.yml` y `docker-compose.adb.yml`, y espera a que la API responda en `/ready`.

URLs:

- Frontend: http://localhost:3000
- API: http://localhost:8000 (o el puerto de `API_PORT`)
- Health check: http://localhost:8000/ready (debe responder 200)
- Documentación interactiva: http://localhost:8000/docs

**Si el puerto 8000 está ocupado** (otro proyecto en Docker), definir en `.env` de la raíz:

```
API_PORT=8001
NEXT_PUBLIC_API_BASE_URL=http://localhost:8001
```

`make adb-up` y `make test-e2e-adb` leen `API_PORT`; para Playwright: `API_URL=http://localhost:8001/api/v1 npx playwright test`.

La primera llamada a `/ready` después de crear el usuario y cargar el esquema puede tardar varios minutos en dar 200 (se observó ~10 min de `503` el 2026-12-07, sin cambios de configuración). `make adb-up` sigue esperando; no hace falta reiniciar.

Para detener los servicios:

```bash
make adb-down
```

Ver logs de la API en tiempo real:

```bash
docker compose -f docker-compose.yml -f docker-compose.adb.yml logs -f api
```

## 6. Testing

Comandos disponibles:

```bash
make test-unit       # 154 tests unitarios de la API
make test-e2e-adb    # 118 tests caja negra contra la API, lecturas de verificación en ADB
```

`make test-e2e` (sin `-adb`) es la variante para SQL Server local: lee la base con `docker exec db sqlcmd`.

```bash
cd tests/ui-e2e && npx playwright test
```

Ejecuta los 10 specs de Playwright del recorrido de usuario. Requiere el frontend y la API arriba. Si las dependencias de `tests/ui-e2e` no están instaladas, instalarlas antes.

### Criterio de "listo para testing"

Todas estas condiciones se cumplen al mismo tiempo:

1. `make adb-check` no reporta objetos inválidos.
2. `http://localhost:8000/ready` responde 200.
3. La suite E2E está en verde (`make test-e2e-adb` y los 10 specs de Playwright).

### Resultados contra `citarioracle` (2026-12-07)

| Suite | Resultado |
|---|---|
| `make adb-check` | 24 tablas × 50 filas (0 fuera de 50..150); 146 objetos, 0 inválidos |
| Unit (`make test-unit`) | 154/154 |
| E2E API (`make test-e2e-adb`) | 118/118 en 3 corridas seguidas (1 falla aislada previa, no reproducida) |
| UI Playwright | 10/10 en 3 de las últimas 4 corridas; 1 falla aislada de `09-horarios` no reproducida (3/3 en aislado) |

Hallazgos corregidos al probar contra ADB (la latencia de OCI destapa carreras que con base local no se ven):

- **Bug del frontend:** `useAuth` borraba el token ante *cualquier* error de `/auth/me`; un fetch abortado al navegar rápido deslogueaba al usuario. Ahora solo un 401 invalida la sesión.
- Tests ajustados a comportamiento correcto: `/public/{slug}/services` con slug inexistente da 404 (desde el fix de seguridad `7128d48`); la redirección por sesión vencida puede ocurrir antes del clic; la paginación espera con reintento a que cambien las filas.

## 6b. Entrega final (P1 a P4) y defensa

Requiere en `.secrets/adb.env`, además de lo de la sección 3, las contraseñas `USR_SUPERADMIN_PASSWORD`, `USR_DUENO_PASSWORD` y `USR_AUDITOR_PASSWORD` (ver la plantilla).

| Comando | Qué hace |
|---|---|
| `make adb-entrega-final CONFIRMAR=si` | Corre `adb-init` y luego los 17 pasos de `database/oracle/entrega-final.sh`: carga a 1.500 filas, P1 (perfiles, roles, usuarios, grants, auditoría), P2 (cifrado y redacción), P4 vistas materializadas, P3 optimización y monitoreo, recompilación, export Data Pump y restauración en `CITARI_RESTORE`. Unos 10 minutos. |
| `make adb-pruebas-final` | Pruebas por usuario de P1 y P2. Los errores ORA- que aparecen son los esperados (accesos negados). |
| `make adb-sql AS=<usuario> FILE=<ruta>` | Corre un script de `database/oracle/` como ADMIN, CITARI o un USR_*. Ejemplo: `make adb-sql AS=ADMIN FILE=defensa/DEFENSA-ADMIN.sql`. |

Verificación esperada: el paso 15 (`99-recompilar-y-verificar.sql`) muestra 1.500 filas y 0 objetos inválidos; el paso 17 muestra los mismos conteos en `CITARI_RESTORE`.

**No correr las pruebas e2e contra la base de la entrega.** `make test-e2e-adb` y Playwright con la app sobre `citarioracle` insertan negocios y clientes de prueba, y los conteos dejan de dar 1.500. Si pasa, se reconstruye con `make adb-entrega-final CONFIRMAR=si`.

La defensa se corre desde SQL Developer con `database/oracle/defensa/DEFENSA-ADMIN.sql`; la guía está en `database/oracle/defensa/README.md`.

## 7. Rotar wallet o cambiar de instancia

### 7.1 Rotar el wallet (misma instancia)

1. Descargar un wallet nuevo desde la consola de OCI.
2. Eliminar el contenido anterior de `.secrets/oracle-wallet/` y descomprimir el nuevo en esa carpeta.
3. Si cambió la contraseña del wallet, actualizar `ORACLE_WALLET_PASSWORD` en `.secrets/adb.env`.
4. Validar la conexión:

```bash
make adb-ping
```

5. Reiniciar los servicios para que tomen la nueva configuración:

```bash
make adb-down && make adb-up
```

El wallet anterior debe borrarse del equipo. No se conserva copia fuera de la carpeta de secretos.

### 7.2 Cambiar de instancia

1. Reemplazar el contenido de `.secrets/oracle-wallet/` con el wallet de la nueva instancia.
2. Actualizar `ORACLE_DSN` con el alias correspondiente (por ejemplo `citarioracle_tp` o `citarioracle_tpurgent`, según el servicio que se use).
3. Actualizar `ORACLE_ADMIN_PASSWORD`, `ORACLE_USER`, `ORACLE_PASSWORD` y `ORACLE_WALLET_PASSWORD` si cambian.
4. Validar la conexión con `make adb-ping`. Si `CITARI` no existe en la nueva instancia, el ping entra como `ADMIN`.
5. Cargar el esquema con `make adb-init` y verificar con `make adb-check`.
6. Reiniciar con `make adb-down && make adb-up`.

## 8. Problemas comunes

| Error o síntoma | Causa probable | Acción |
|---|---|---|
| `ORA-01017` | Usuario o contraseña incorrectos. | Revisar `ORACLE_USER` y `ORACLE_PASSWORD` en `.secrets/adb.env`. Si la contraseña cambió, pedirla por canal privado. |
| `ORA-28000` | La cuenta está bloqueada. | Conectar como `ADMIN` y ejecutar `ALTER USER <usuario> ACCOUNT UNLOCK;`. |
| `ORA-12506` o timeout de conexión | La ACL de red de la ADB no incluye la IP del equipo. | Pedir a quien administra la instancia que agregue la IP a la ACL. |
| `DPY-4011` o error relacionado con "wallet password" | Falta `ORACLE_WALLET_PASSWORD` o es incorrecta. | Completar la variable con la contraseña definida al descargar el wallet, o correr `make adb-wallet-pem` y dejarla vacía. |
| `/ready` da 503 y cada intento tarda ~60 s | Se agotan los 20 reintentos del `tnsnames.ora` (`retry_count=20`, `retry_delay=3`). | Verificar con `make adb-ping`; si SQLcl conecta, esperar (se observó transitorio tras la carga inicial). |
| `make adb-up` falla con `address already in use` en 8000 | Otro servicio usa el puerto. | `API_PORT=8001` en `.env` (ver sección 5). |
| `ORA-01950` | Sin cuota (quota) en el tablespace `DATA`. | Conectar como `ADMIN` y asignar cuota al usuario `CITARI` en `DATA`. |

Si el error no está en la tabla, revisar `docker compose -f docker-compose.yml -f docker-compose.adb.yml logs api` y la salida de `make adb-ping`.

## 9. Seguridad

### 9.1 Qué nunca se commitea

- La carpeta `.secrets/`, incluido `.secrets/adb.env` y `.secrets/oracle-wallet/`.
- Los archivos del wallet en cualquier ubicación del repositorio (`ewallet.pem`, `ewallet.p12`, `cwallet.sso`, `tnsnames.ora`, `sqlnet.ora` y similares).
- Archivos `.env` con valores reales.

Solo se versiona la plantilla `.secrets.example/adb.env.example`, que no contiene valores. Antes de cada commit, revisar `git status` y confirmar que ninguno de estos archivos aparece como nuevo o modificado.

### 9.2 Cómo se comparten las credenciales

- Las contraseñas y el archivo del wallet se entregan por un canal privado (gestor de contraseñas o mensaje cifrado). No se pegan en chats, issues, pull requests, documentación ni capturas de pantalla.
- El wallet se comparte como archivo aparte, nunca como parte del repositorio.
- Si una credencial se expone, cambiarla de inmediato desde `ADMIN` con `ALTER USER` y descargar un wallet nuevo, luego seguir la sección 7.1.

### 9.3 Cifrado

ADB cifra los datos en reposo con TDE por defecto. Los datos sensibles adicionales se protegen a nivel de columna, según lo definido en el esquema.
