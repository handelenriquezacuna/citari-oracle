# Guion de defensa en SQL Developer

## Uso rapido

1. En SQL Developer, abre la conexion indicada y luego el archivo correspondiente.
2. Presiona **F5** para ejecutar el archivo completo.
3. Las notas que empiezan con `--` son comentarios para leer en el codigo; no se ejecutan ni aparecen en la salida.

Para una presentación simple, usa solo [DEFENSA-ADMIN.sql](DEFENSA-ADMIN.sql): conecta como **ADMIN**, abre ese archivo y presiona **F5**. Reúne en orden la historia del proyecto, el modelo, seguridad, auditoría, rendimiento y recuperación. Los otros scripts de esta carpeta son pruebas complementarias por usuario; no hacen falta para correr la defensa principal.

En `D3` y `D4`, Oracle debe rechazar algunas acciones: eso demuestra que esos usuarios no tienen permiso. En el script principal hay un solo error a propósito: el ORA-00001 de la doble reserva (sección 2), que prueba que el índice único funciona. Cualquier otro error hay que revisarlo antes de presentar.

Estos archivos son guiones de consulta y demostracion; no reinstalan la base ni sustituyen los scripts de construccion.

La defensa final de SC-503 pide demostrar administración de usuarios y auditoría, seguridad, respaldo y recuperación, vistas materializadas, monitoreo y optimización. El script principal reúne estas pruebas en una sola ejecución como ADMIN; no sustituye el informe técnico ni las evidencias que se muestran en la consola de OCI.

La historia que se presenta es: Citari resuelve la coordinación de reservas para varios negocios; el modelo organiza clientes, servicios, sedes, disponibilidad y reservaciones; las restricciones y la lógica PL/SQL protegen el flujo; los roles separan responsabilidades; cifrado y auditoría protegen los datos; finalmente, monitoreo, optimización y respaldos prueban que la base se puede operar y recuperar.

| Script | Conexion | Uso |
|---|---|---|
| `DEFENSA-ADMIN.sql` | ADMIN | Presentacion principal completa |
| `D3-USR_AUDITOR.sql` | USR_AUDITOR | Prueba opcional de permisos del auditor |
| `D4-USR_DUENO.sql` | USR_DUENO | Prueba opcional de permisos del dueño |
| `D5-USR_SUPERADMIN.sql` | USR_SUPERADMIN | Prueba opcional del administrador de Citari |

El enunciado oficial pide al menos 10 tablas y entre 50 y 150 registros por tabla. El modelo base de esta entrega tiene 24 tablas: 21 con 50 filas y 3 tablas de operación con 150 filas cada una (1.500 filas en total). La tabla adicional de datos cifrados y las tablas `PERF_` de pruebas no forman parte de ese conteo base.

## 0. Antes de exponer

- Confirma que la conexion `citari_ADMIN` funciona. Las otras conexiones solo hacen falta si vas a correr las pruebas opcionales por usuario.
- Ejecuta `DEFENSA-ADMIN.sql` completo una vez antes de la defensa; los errores se corrigen antes, no durante la exposición.
- Confirma que `CITARI_RESTORE` existe y está bloqueado, que el Data Pump cifrado aparece en `DATA_PUMP_DIR` y que las vistas materializadas están creadas.
- Deja abierta la consola de OCI para mostrar la evidencia que no se obtiene por SQL: respaldos automáticos, respaldo manual/clon y Performance Hub.
- Conserva a mano el informe técnico y los scripts para entrega. El documento del proyecto indica el nombre `SC_503_Avance2_NumeroGrupo`; valida con el docente el formato del comprimido/PDF que solicita el Campus Virtual.

## 1. Crear las conexiones (una vez)

En SQL Developer: **Nueva conexión**, con estos valores para las cinco:

- **Tipo de conexión:** Cloud Wallet
- **Archivo de configuración:** el `Wallet_citarioracle.zip` original (no el de `.secrets/`)
- **Servicio:** `citarioracle_tp`
- **Nombre de la conexión:** `citari_ADMIN`, `citari_CITARI`, `citari_USR_AUDITOR`, `citari_USR_DUENO`, `citari_USR_SUPERADMIN`
- **Usuario y contraseña:** el usuario es `ADMIN`, `CITARI`, `USR_AUDITOR`, `USR_DUENO` o `USR_SUPERADMIN` (no el nombre de la conexión) y la contraseña es la de `.secrets/adb.env`. No marques "Guardar contraseña" en una computadora compartida.

Prueba cada conexión con **Probar** antes de la exposición.

> **Ojo con el bloqueo.** Los perfiles bloquean la cuenta al tercer intento fallido (`FAILED_LOGIN_ATTEMPTS 3`). Si una conexión falla dos veces, revisa la contraseña antes de reintentar. Para desbloquear, como ADMIN: `ALTER USER usr_dueno ACCOUNT UNLOCK;`

## 2. Cómo correrlos

1. Abre la conexión `citari_ADMIN` y luego `DEFENSA-ADMIN.sql` (**Archivo → Abrir**).
2. Ejecuta con **F5 (Ejecutar script)**, no con Ctrl+Enter.
3. Para enfocar una sección en vivo, selecciónala y presiona F5: solo corre lo seleccionado.
4. El guion principal se corre como ADMIN. Las pruebas opcionales D3-D5 sí requieren conectarse con el usuario indicado en cada archivo.

Si alguien prefiere la terminal, el mismo script corre igual desde el repo:

```bash
make adb-sql AS=ADMIN FILE=defensa/DEFENSA-ADMIN.sql
```

## 3. Pruebas opcionales de permisos

En D3 y D4 algunos rechazos son el resultado esperado: demuestran que los permisos funcionan.

| Script | Sentencia | Error esperado | Qué significa |
|---|---|---|---|
| D3 | `INSERT` / `UPDATE` sobre tablas de CITARI | ORA-41900 | El rol solo tiene SELECT. En ADB 23ai la escritura sin privilegio da ORA-41900, no ORA-01031. |
| D3 | Conteo de privilegios `CREATE TABLE`, `CREATE USER`, `CREATE ROLE` | 0 | No tiene privilegios de creación ni administración del esquema. |
| D3 | `SELECT` sobre `citari.superadmins` | ORA-00942 | La tabla no existe para él: no tiene ningún grant sobre ella. |
| D3 | `SELECT` sobre la vista descifrada | ORA-00942 | No tiene grant sobre la vista. |
| D3 | Llamar a `citari_sec.pkg_cifrado.descifrar` | ORA-00904 | Sin `EXECUTE`, Oracle ni siquiera resuelve el nombre: no revela que la función existe. |
| D4 | `INSERT` en `estados_reservaciones` | ORA-41900 | Los catálogos son de solo lectura para el dueño. |
| D4 | `SELECT` sobre `superadmins`, `duenos`, `registros` | ORA-00942 | Tablas de plataforma fuera de su alcance. |
| D5 | Conteo de privilegios `CREATE/ALTER/DROP USER` y roles | 0 | El superadmin de Citari administra datos de negocio, no usuarios ni roles de Oracle. |

El script principal `DEFENSA-ADMIN.sql` sigue aunque haya un error, para que la demostración de la doble reserva (ORA-00001, con su detalle ORA-03301) no corte la presentación. Cualquier otro error es inesperado: corrígelo antes de presentar.

## 4. Puntos para narrar

**Contexto.** Base `citarioracle` en Oracle Autonomous Database 23ai. El esquema CITARI es el dueño de los objetos; nadie se conecta como CITARI en la aplicación de producción, solo los usuarios de rol.

**Apertura (DEFENSA-ADMIN).** Explica el problema que resuelve Citari y recorre una reserva real relacionando negocio, cliente, servicio, sede y estado. Señala que el diagrama ER, el modelo físico, índices y restricciones se adjuntan al informe; la salida SQL demuestra que las relaciones están implementadas. La normalización se justifica en el informe técnico, no se infiere solo de los conteos.

**Cierre sugerido.** “Citari implementa el ciclo de reservas sobre un modelo relacional íntegro. Demostramos quién puede leer o modificar cada dato, cómo se protegen y auditan los datos sensibles, cómo detectamos una consulta costosa y qué evidencia tenemos de recuperación. En Autonomous Database usamos Performance Hub y Database Actions donde el servicio no ofrece Enterprise Manager clásico. El informe técnico documenta las decisiones, resultados y límites, y la entrega adjunta los scripts.”

**P1, usuarios y auditoría (DEFENSA-ADMIN sección 3, D3, D4, D5).**
- Tres perfiles con contraseñas fuertes, intentos fallidos y tiempo de inactividad. `resource_limit = TRUE`, así que los límites de recursos se aplican.
- Tres roles con mínimo privilegio. La matriz de grants (S/I/U/D) muestra quién puede qué en cada tabla.
- Cuatro políticas de Unified Auditing: inicios de sesión fallidos, DDL sobre tablas, uso de privilegios y acceso a datos sensibles (excepto el propio CITARI).
- D3, D4 y D5 prueban los roles en vivo: lo permitido funciona y lo prohibido da el error esperado.
- En la pista de auditoría (D3, sección 5) la columna CODIGO dice 0 si se permitió, 1031 si faltó un privilegio de sistema y 2004 (violación de seguridad) si intentó leer una tabla sin permiso. El usuario solo vio ORA-00942, pero la auditoría guarda la causa real.

**P2, seguridad (DEFENSA-ADMIN sección 4, D3, D5).**
- En reposo: TDE con AES-256 en los tablespaces.
- En tránsito: TCPS con mTLS por el wallet.
- Contraseñas de la aplicación: bcrypt (`$2b$`, 60 caracteres), nunca en claro.
- Columna sensible: el documento de identidad se guarda como RAW cifrado con AES-256 CBC. La llave vive en el esquema `CITARI_SEC`, sin login. Cifrar el mismo texto dos veces da resultados distintos porque el IV es aleatorio.
- Redacción: el auditor ve correos y teléfonos enmascarados; el superadmin los ve completos.

**P3, monitoreo y optimización (DEFENSA-ADMIN sección 5).**
- Sesiones activas, segmentos más grandes y el SQL más costoso.
- Demostración en vivo con la consulta real de la API (dominio 7, reservas confirmadas, página de 20). Con el índice INVISIBLE el plan lee toda la tabla y ordena (`WINDOW SORT`, unas 4.050 lecturas lógicas). Con el índice VISIBLE usa `IX_PERF_RESERV_DOM_FECHA` con `WINDOW NOSORT STOPKEY` (unas 66 lecturas). Mira la columna `Buffers`. El script deja el índice VISIBLE.
- Las tablas PERF ocupan poco a pesar de sus 100.000 filas porque ADB comprime con Hybrid Columnar Compression por defecto.
- El proyecto menciona Enterprise Manager; Autonomous Database no expone Enterprise Manager clásico. Presenta SQL Developer junto con OCI Performance Hub y Database Actions como las herramientas disponibles, y confirma con el docente que acepta esta sustitución.

**P4, respaldos y vistas materializadas (DEFENSA-ADMIN secciones 6 y 7).**
- Exportación Data Pump cifrada (`ENCRYPTION=ALL`) en `DATA_PUMP_DIR` y restauración en el esquema `CITARI_RESTORE` (bloqueado): los conteos coinciden tabla por tabla.
- Los respaldos automáticos de ADB se muestran en la consola de OCI, no desde SQL.
- Las MV precalculan los reportes. El `EXPLAIN PLAN` compara el query directo contra la MV, el `MINUS` prueba que dan lo mismo y `DBMS_MVIEW.REFRESH` las actualiza bajo demanda.

## 5. Inicio de sesión fallido en vivo (opcional)

1. En SQL Developer, conecta como `citari_USR_DUENO` con una contraseña equivocada. **Máximo dos veces**.
2. En `citari_ADMIN`, vuelve a correr en DEFENSA-ADMIN la consulta de la pista de auditoría (sección 3): aparecen las filas LOGON con código 1017.
3. Si por error llegas a tres intentos, desbloquea como se indica en la sección 1.

Unified Auditing puede tardar unos segundos en mostrar el registro. Si no aparece, espera y vuelve a consultar.

## 6. Capturas de consola (fuera de SQL Developer)

Estas evidencias salen de la consola de OCI y no de un script. Tómalas antes de la defensa:

- **Respaldos automáticos:** frecuencia y retención reales.
- **Respaldo manual y restauración por clon.**
- **Performance Hub:** sesiones y SQL más costoso, mientras corre la demostración de P3.
- **Database Actions:** el mismo panorama visto desde la web.

## 7. Qué no hacer el día de la defensa

- No corras pruebas e2e contra esta base: ni `make test-e2e-adb` ni Playwright (`tests/ui-e2e`) con la app levantada sobre `citarioracle`. Crean negocios "Negocio E2E …" y clientes, y los conteos dejan de dar 1.500. Si pasa, reconstruye con `make adb-entrega-final CONFIRMAR=si`.
- No corras `099-teardown.sql` ni `059-limpiar-restore.sql`.
- Si necesitas reconstruir todo desde cero: `make adb-entrega-final CONFIRMAR=si` y luego `make adb-pruebas-final`.
