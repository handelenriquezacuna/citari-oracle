# Monitoreo y optimización (SC-503, entrega final)

## 1. Plan de monitoreo

El plan se redactó para la base Autonomous Database Transaction Processing `citarioracle` (Oracle AI Database 26ai), en la que se ejecuta la aplicación Citari. Cubre las tres categorías del enunciado: disponibilidad, desempeño y capacidad. Cada fila indica qué se mide, con qué herramienta, con qué frecuencia, desde qué valor se actúa y quién actúa. Las consultas que sustentan las mediciones están en `database/oracle/04-monitoreo/041-consultas-monitoreo.sql` y su salida real en `docs/oracle/evidencias/final/p3-monitoreo.md`.

Los umbrales se fijaron a partir de lo observado el 7 de diciembre de 2026. La instancia tenía `cpu_count` igual a 3, un límite de 150 sesiones (`SESSIONS`), 3 sesiones de usuario (2 % del límite), 160 filas en `V$SESSION`, 0,23 sesiones activas promedio y una relación de tiempo de CPU sobre tiempo de base de datos de 82 %. El esquema de la aplicación ocupaba 6,8 MB en total (tablas, índices y LOB) y el tablespace `DATA` usaba 274,8 MB. Con esta carga ninguna métrica se acerca a un umbral, de modo que los valores elegidos se justifican por el comportamiento esperado de un servicio gestionado y no por una crisis observada.

**Tabla 1. Plan de monitoreo: disponibilidad**

| Qué se mide | Herramienta | Frecuencia | Umbral y razón | Quién actúa y qué hace |
|---|---|---|---|---|
| Estado del servicio (Disponible, Detenido, Mantenimiento) y eventos de mantenimiento | Consola de OCI, estado del ciclo de vida y Eventos; suscripción por correo | Continuo (evento) y revisión semanal del calendario de mantenimiento | Cualquier estado distinto de Disponible por más de 5 minutos; ventana de mantenimiento anunciada | Administrador de la base: confirma en la consola si es mantenimiento o falla; si es falla, abre solicitud de soporte y avisa al dueño del sistema |
| Conexión efectiva a la base (`V$INSTANCE.STATUS = OPEN`, `LOGINS = ALLOWED`) y el endpoint `/ready` de la API | Consulta D1 de 041 y comprobación de `/ready` | Cada 5 minutos (sonda automática) | 2 fallos consecutivos de `/ready` (10 minutos): un fallo aislado puede ser una reconexión del pool | Responsable de la API: reinicia el contenedor de la API; si persiste, escala al administrador de la base |
| Logins fallidos (`UNIFIED_AUDIT_TRAIL`, `ACTION_NAME = 'LOGON'`, `RETURN_CODE <> 0`) | Consultas D4 y D5 de 041; reporte del usuario auditor | Diaria (revisión) | 3 fallos de un mismo usuario en una hora, igual al `FAILED_LOGIN_ATTEMPTS` de los perfiles de P1 (3 en `PERFIL_ADMINISTRATIVO` y `PERFIL_OPERATIVO`); más de 10 fallos totales en un día | Auditor: identifica origen y usuario; el administrador desbloquea la cuenta si fue legítimo o rota la contraseña si no |
| Cuentas bloqueadas (`DBA_USERS.ACCOUNT_STATUS`) | Consulta D6 de 041 | Diaria | Cualquier usuario de la aplicación (CITARI o `USR_*`) en estado LOCKED | Administrador: investiga la causa en la auditoría antes de desbloquear |

**Tabla 2. Plan de monitoreo: desempeño**

| Qué se mide | Herramienta | Frecuencia | Umbral y razón | Quién actúa y qué hace |
|---|---|---|---|---|
| Utilización de CPU del servicio | Métrica `CpuUtilization` de OCI con alarma; Performance Hub | Cada minuto (métrica), alarma sobre 15 minutos | Más de 80 % sostenido durante 15 minutos: deja 20 % de margen antes de que las consultas se encolen, y 15 minutos evita alarmas por picos de un lote | Administrador: abre Performance Hub, identifica las sentencias de mayor tiempo de CPU y decide entre optimizar o ampliar ECPU (o activar el autoescalado) |
| Sentencias más costosas (lecturas lógicas, tiempo transcurrido) | Consultas P1 y P2 de 041 (`V$SQL`); pestaña SQL de Performance Hub | Semanal y tras cada despliegue | Una sentencia con más de 1.000 lecturas lógicas por ejecución o más de 100 ms promedio, o que sume más del 10 % del tiempo total; la API es transaccional y sus consultas deberían tocar decenas de bloques | Responsable de la base de datos: obtiene el plan (`DBMS_XPLAN`), propone índice o reescritura y la mide como en `042` y `043` antes de aplicarla |
| Esperas (clase y evento) | Consultas P3, P4 y P5 de 041 (`V$SYSTEM_EVENT`, `V$SESSION`); Performance Hub, actividad | Semanal; al recibir una queja de lentitud | Una clase de espera distinta de Idle que concentre más del 50 % del tiempo de espera, o esperas de bloqueo de fila (`enq: TX - row lock contention`) de más de 5 segundos acumulados por hora | Administrador: si son esperas de E/S, revisa índices faltantes; si son bloqueos, identifica la sesión bloqueante con Database Actions |
| Sesiones activas | Consultas D2 y D3 de 041; monitor de sesiones de SQL Developer | Cada 15 minutos durante horario de servicio | Más de 5 sesiones activas simultáneas con más de 60 segundos en el mismo estado, o más de 3 sesiones activas por CPU disponible | Administrador: revisa la sentencia (`SQL_ID`) y, si es una consulta de reporte, la reprograma fuera de horario |
| Relación CPU sobre DB time y lecturas lógicas por segundo | Consultas P6 y P7 de 041 (`V$CON_SYSMETRIC`, `V$SYS_TIME_MODEL`); Performance Hub | Diaria | CPU/DB time por debajo de 60 % indica que se espera más de lo que se computa | Administrador: investiga esperas antes de ampliar CPU |

**Tabla 3. Plan de monitoreo: capacidad**

| Qué se mide | Herramienta | Frecuencia | Umbral y razón | Quién actúa y qué hace |
|---|---|---|---|---|
| Almacenamiento usado frente al aprovisionado | Métrica `StorageUtilization` de OCI con alarma; consulta C1 de 041 | Diaria | Revisión a 70 % y acción a 85 %: ADB permite ampliar sin detener el servicio, pero la ampliación se hace con anticipación y no durante un incidente. El valor base de 100 % es el almacenamiento aprovisionado que muestre la consola para `citarioracle` (el servicio tiene un mínimo de almacenamiento que debe confirmarse en la consola; los 1.120 GB que reporta `DBA_TABLESPACE_USAGE_METRICS` son un máximo lógico del tablespace, no el aprovisionado) | Administrador: a 70 % revisa el crecimiento; a 85 % amplía almacenamiento desde la consola y propone limpiar datos de bitácora |
| Crecimiento por tabla e índice del esquema CITARI | Consultas C2, C3 y C4 de 041 (`DBA_SEGMENTS`) | Semanal | Una tabla que crezca más de 20 % en una semana, o un índice mayor que su tabla | Responsable de la base de datos: revisa la retención de `registros` y los índices que no se usan |
| Sesiones simultáneas frente al límite | Consultas C5, C6 y C7 de 041 | Cada 15 minutos en horario de servicio | 80 % del parámetro `SESSIONS` (120 de 150) y, por usuario, igual a `SESSIONS_PER_USER` del perfil (1 para `USR_SUPERADMIN` y `USR_AUDITOR`, 2 para `USR_DUENO`) | Administrador: cierra sesiones ociosas (`IDLE_TIME` de 15 y 30 minutos ya lo hace) y evalúa el tamaño del pool de la API |
| Espacio temporal y de deshacer | Consulta C1 de 041 (`TEMP`, `UNDO_8`) | Diaria | Más de 70 % de `UNDO_8` o `TEMP` | Administrador: localiza la sentencia que lo consume en Performance Hub |

Nota sobre Enterprise Manager. El enunciado menciona herramientas administrativas como Enterprise Manager. En Autonomous Database no se ofrece Enterprise Manager ni acceso al sistema operativo, porque el servicio es gestionado por Oracle. Las capacidades equivalentes están en Performance Hub (actividad, SQL, esperas), Database Actions (SQL, sesiones), las métricas y alarmas de OCI y SQL Developer (plan de ejecución, Autotrace, monitor de sesiones). Queda por confirmar con el profesor que estas herramientas se aceptan en su lugar; su respuesta se anotará aquí: _pendiente_.

## 2. Cómo se detectaron las consultas ineficientes

La base de la aplicación contiene 1.500 filas, de modo que casi todas las sentencias terminan en menos de 1 milisegundo y no revelan problemas de plan. La consulta P1 de 041 (sentencias de CITARI ordenadas por lecturas lógicas en `V$SQL`) confirma que lo más costoso son los lotes de carga y de comparación del propio proyecto, no las consultas de la API: la consulta de listado de bloques de la API (`SQL_ID guwdpb6c4q7cq`) acumuló 150 lecturas lógicas en 16 ejecuciones, menos de 10 por ejecución.

Para observar el comportamiento a escala se crearon copias con volumen (`database/oracle/04-monitoreo/042-optimizacion.sql`): `PERF_BLOQUES` y `PERF_RESERVACIONES`, de 100.000 filas cada una, generadas con `CONNECT BY` a partir de los dominios, localidades, clientes y servicios reales, con los mismos índices (clave primaria y llaves foráneas) que las tablas reales, y vistas `PERF_V_*` idénticas a las reales. Ninguna tabla real ni su índice se modificó. Se eligieron dos consultas reales de la API distintas de la agenda diaria, que el Avance 1 ya cubrió: la de disponibilidad pública (`availability_repository`, sobre `v_estado_disponibilidad`) y el listado de reservaciones del dueño (`booking_repository.list_by_tenant`, sobre `v_detalle_reservaciones`, página 1 filtrada por estado). La medición se hizo con 20 ejecuciones por variante, caché de resultados desactivada y lecturas lógicas y tiempo tomados de `V$SQL`, más el plan real con `DBMS_XPLAN.DISPLAY_CURSOR(..., 'ALLSTATS LAST')`. Esto se ejecuta como ADMIN porque CITARI no tiene `SELECT` sobre las vistas dinámicas necesarias (`User has no SELECT privilege on V$SQL`); se prefirió no ampliar los privilegios de la cuenta de la aplicación.

## 3. Qué se cambió y mejora medida

**Tabla 4. Resultado antes y después (promedio de 20 ejecuciones)**

| Consulta | Cambio | Lecturas lógicas antes | Lecturas lógicas después | Tiempo antes (ms) | Tiempo después (ms) | Plan |
|---|---|---|---|---|---|---|
| 2. Listado de reservaciones por dominio y estado (`v_detalle_reservaciones`) | Índice `(dominio_id, fecha_inicio DESC, reserva_id DESC)` en la copia | 4.053 | 67 | 14,82 | 1,04 | Cambia de `WINDOW SORT PUSHED RANK` sobre 2.000 filas a `INDEX RANGE SCAN` con `WINDOW NOSORT STOPKEY` |
| 1. Bloques libres de un dominio (`v_estado_disponibilidad`) | Índice `(dominio_id, activo, fecha_de_bloque, fecha_inicio)` | 84 | 78 | 6,15 | 6,04 | Sin cambio (mismo plan hash 1803156475) |
| 1. Bloques libres, reescrita con `NOT EXISTS` | Reescritura, sin índice nuevo | 84 | 69 | 6,15 | 5,71 | Plan distinto (2772074859), mejora marginal |

En la consulta 2, el plan original leía las 2.000 reservaciones del dominio, las ordenaba todas y descartaba 1.980, y ejecutaba 2.000 veces la subconsulta lateral que obtiene el primer correo del cliente (4.000 buffers solo en esa parte). El índice compuesto entrega las filas ya en el orden pedido, la lectura se detiene al llegar a 20 y la subconsulta lateral solo corre para esas 20. La mejora es de 60 veces en lecturas lógicas y 14 veces en tiempo. El índice no duplica ninguno existente: los índices de `reservaciones` son de una sola columna (`dominio_id`, `cliente_id`, `servicio_id`, `localidad_id`, `estado_reservacion_id`, y el único sobre `bloque_disponibilidad_id`), y ninguno cubre fecha. Un índice sobre `dominio_id` no basta porque obliga a ordenar.

En la consulta 1 el resultado es negativo y se informa como tal: con 100.000 filas el optimizador sigue eligiendo la lectura completa de `PERF_BLOQUES`, que Exadata resuelve con 27 buffers, y el índice nuevo no se usa; la reescritura mejora un 18 % las lecturas y un 7 % el tiempo, una diferencia que no justifica cambiar el código. Se concluye que esta consulta no necesita optimización a este volumen. Las estadísticas se recolectaron con `DBMS_STATS.GATHER_TABLE_STATS` tras crear las copias y tras los índices, de modo que el resultado no se debe a estadísticas desactualizadas.

Límites: los datos son sintéticos y uniformes (50 dominios con 2.000 reservaciones cada uno), por lo que la ganancia real dependerá de la distribución de la producción; el índice de la consulta 2 se probó solo en la copia y trasladarlo a `reservaciones` es una decisión del equipo, que debe valorar el costo en inserciones (la tabla recibe una escritura por reserva). Las capturas de Performance Hub, Database Actions, SQL Developer y las alarmas de OCI están pendientes y se listan en la sección 7 de la evidencia: `[Figura 1: Performance Hub]`, `[Figura 3: plan en Database Actions]`, `[Figura 6: Autotrace en SQL Developer]`.

## Referencias

Oracle. (s. f.). *Oracle Autonomous Database Serverless documentation*. https://docs.oracle.com/en/cloud/paas/autonomous-database/serverless/adbsb/

Oracle. (s. f.). *Oracle Database SQL Tuning Guide*. https://docs.oracle.com/en/database/oracle/oracle-database/23/tgsql/

Oracle. (s. f.). *Oracle Database Reference* (vistas V$ y DBA_). https://docs.oracle.com/en/database/oracle/oracle-database/23/refrn/

Oracle. (s. f.). *Oracle Database PL/SQL Packages and Types Reference* (DBMS_XPLAN, DBMS_STATS). https://docs.oracle.com/en/database/oracle/oracle-database/23/arpls/
