# Revisión de la base PROYECTOUFI contra el enunciado (Entrega final)

Fecha: 2026-12-08. Revisó: Persona 2. Base: Autonomous Database `PROYECTOUFI` (Oracle 19c, 19.33), esquema `CITARI`.
Método: consultas de solo lectura como ADMIN sobre el diccionario de datos. Esta es la base que vamos a entregar y defender.

## Resumen

| Punto del enunciado | Estado en PROYECTOUFI | Responsable | Qué falta |
|---|---|---|---|
| Avance 1: esquema exclusivo | Hecho: `CITARI` | — | Nada |
| Avance 1: ≥ 3 usuarios con rol y perfiles | Hecho: `USR_SUPERADMIN`, `USR_DUENO`, `USR_AUDITOR`; perfiles con `SESSIONS_PER_USER`, `IDLE_TIME`, 3 intentos fallidos, vida de contraseña y función de verificación | P1 | Nada |
| Avance 1: ≥ 10 tablas con PK, FK, restricciones, índices | Hecho: 24 tablas, 24 PK, 31 FK, 8 UNIQUE, 18 CHECK, 37 índices no PK | — | Nada |
| Avance 1: 50 a 150 registros por tabla | **Cuatro tablas exceden el rango**: `REGISTROS` 33 050, `RESERVACIONES` 30 150, `CLIENTES` 5 050, `CLIENTES_CORREOS` 5 050 | P3 / P4 | Justificarlo en el informe (volumen para medir la optimización) o volver a 150 antes de entregar. Decisión de grupo |
| 1. Permisos específicos por usuario | Hecho: `ROL_SUPERADMIN` CRUD sobre 23 tablas, `ROL_DUENO_DOMINIO` sobre 6, `ROL_AUDITOR` solo SELECT | P1 | La lista de tareas dice "solo CREATE SESSION": **ya no es cierto** |
| 1 y 2. Auditoría de actividades | Hecho parcial: `POL_CITARI_OPERACIONES` (ALL sobre `CLIENTES`, `RESERVACIONES`, `SERVICIOS`) para los 3 usuarios; hay 5 registros en `UNIFIED_AUDIT_TRAIL` | P1 | Generar más actividad para la evidencia y la consulta de auditoría |
| 2. Cifrado de datos sensibles | **Aplicado hoy por P2** (ver abajo) | P2 | Las pruebas con sesión de auditor y superadmin (ver "Pendiente") |
| 3. Plan de respaldos y restauración | **No hay rastro en la base**: `DATA_PUMP_DIR` vacío | P4 | Ejecutar `05-respaldos-mv/052` y `053` del repo en PROYECTOUFI |
| 3. Vistas materializadas y desnormalización | **No hay vistas materializadas** | P4 | Ejecutar `05-respaldos-mv/051` en PROYECTOUFI |
| 4. Plan de monitoreo y optimización | No se ve en el diccionario (son consultas y mediciones) | P3 | Correr `04-monitoreo/041-043` en PROYECTOUFI y sacar el antes y el después aquí |

## Otros hallazgos

- **El esquema `ADMIN` tiene una copia de las 24 tablas** y dos jobs `PIPELINE$1/2` (deshabilitados). Probablemente se corrieron scripts conectado como ADMIN. Los objetos del proyecto están en `CITARI`. Conviene borrar la copia o justificarla, para que no confunda en la defensa.
- **`CITARI` solo tiene tablas, índices y secuencias.** Los procedimientos, funciones, vistas y triggers están en `CITARI_DEV`. Si la defensa muestra lógica de negocio en PL/SQL, hay que decidir en qué esquema vive.
- **El repo y PROYECTOUFI no coinciden en dos decisiones de P1 y P3.** El guion `database/oracle/defensa/README.md` presenta 4 políticas de Unified Auditing (sesiones fallidas, DDL, uso de privilegios y acceso a datos sensibles); en PROYECTOUFI solo existe `POL_CITARI_OPERACIONES`. El repo mantiene las tablas base en 50/150 filas y mide la optimización en tablas `PERF_` aparte; en PROYECTOUFI el volumen se cargó directo en las tablas base. Hay que alinear el informe con la base que se entrega.
- La base es **19c**, no 23ai. Algunos textos del repo mencionan errores propios de 23ai (ORA-41900). En 19c aparece el ORA-01031 clásico.
- Los perfiles tienen `SESSIONS_PER_USER = 1` en `PERFIL_ADMINISTRATIVO`. Si dos personas abren sesión con `USR_AUDITOR` a la vez, la segunda recibe ORA-02391. Tenerlo en cuenta durante la defensa.

## Lo que aplicó P2 en PROYECTOUFI (2026-12-08)

| Script | Como | Resultado |
|---|---|---|
| `03-seguridad/031-cifrado.sql` | ADMIN | Esquema `CITARI_SEC` sin login (`NO AUTHENTICATION`), llave AES-256 de 32 bytes, paquete `PKG_CIFRADO` válido |
| `03-seguridad/031b-cifrado-citari.sql` | ADMIN (fija `CURRENT_SCHEMA = CITARI`) | Tabla `CLIENTES_DATOS_SENSIBLES` con 5 050 documentos cifrados, función `FN_DESCIFRAR_SENSIBLE`, vista `V_CLIENTES_SENSIBLES_DESCIFRADO` |
| `03-seguridad/031c-grants-roles.sql` | ADMIN | `EXECUTE` del paquete y `SELECT` de la vista solo para `ROL_SUPERADMIN` |
| `03-seguridad/033-redaccion.sql` | ADMIN | Data Redaction de `CORREO` y `TELEFONO` de clientes cuando la sesión tiene `ROL_AUDITOR` |
| `03-seguridad/032a-pruebas-seguridad-admin.sql` | ADMIN | Pruebas de cifrado en reposo y en tránsito, bcrypt, aislamiento de la llave y contraseña débil: todas como se esperaba |

Para deshacer: `DROP USER citari_sec CASCADE`, `DROP TABLE citari.clientes_datos_sensibles`, `DROP VIEW citari.v_clientes_sensibles_descifrado`, `DROP FUNCTION citari.fn_descifrar_sensible` y `DBMS_REDACT.DROP_POLICY` de las dos políticas.

## Pendiente de P2

Las pruebas 032b (como `CITARI`), 032c (como `USR_AUDITOR`) y 032d (como `USR_SUPERADMIN`) necesitan una sesión con esos usuarios. Hay dos caminos:

1. **Quien tenga las contraseñas** abre SQL Developer con ese usuario y ejecuta el script con F5 (Run Script). Después pasa la salida o una captura a P2.
2. **Proxy con la contraseña de ADMIN**: `030-proxy-pruebas.sql` habilita conectarse como `ADMIN[USR_AUDITOR]` (la sesión recibe solo los roles del auditor) y `039-quitar-proxy.sql` lo revoca al terminar. Requiere que el grupo lo apruebe, porque modifica temporalmente a usuarios compartidos.
