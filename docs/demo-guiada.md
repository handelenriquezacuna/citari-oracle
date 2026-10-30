# Demo guiada de Citari: del registro a la concurrencia, con verificación en la base de datos

Curso SC-503 Administración de Bases de Datos. Este documento se lee en voz alta frente al profesor y al equipo. Cada paso tiene el mismo orden: qué haces en la pantalla, qué pasa en el backend, qué consulta corres en SQL Developer, qué resultado esperar y qué decir.

Todo lo que aparece como "resultado" salió de una corrida real contra Oracle Autonomous Database 19c, esquema `CITARI_DEV`, el 2026-10-29. Los datos se crearon por la API con los mismos endpoints que usa la interfaz. Las consultas están en `database/oracle/api-dev/demo/verificacion-demo.sql`, con el número de sección que se cita aquí (por ejemplo "C2" es la consulta C2 de ese archivo). Las referencias `archivo:línea` salen de `docs/workflow-aplicacion.md`.

Abreviaturas: `SP` = `database/oracle/api-dev/05-procedimientos.sql`, `TR` = `06-triggers.sql`, `FN` = `03-funciones.sql`, `db.py` = `apps/api/app/db.py`. Las horas guardadas en la base están en UTC; Costa Rica es UTC-6 (por ejemplo, `2026-10-30 01:45` UTC es el 29 de octubre a las 19:45 en Costa Rica).

## Contenido

1. Preparación (5 minutos)
2. Paso A: registrar el negocio y activarlo
3. Paso B: configurar el negocio
4. Paso C: el cliente reserva
5. Paso D: consultar por código y reagendar
6. Paso E: confirmar y completar
7. Paso F: cancelación del cliente
8. Paso G: doble reserva (409)
9. Paso H: suspender y reactivar
10. Concurrencia en vivo con dos ventanas
11. Completitud de datos: qué guarda cada pantalla
12. Hallazgos y recomendaciones
13. Cierre: reportes con las vistas
14. Anexo: datos de la corrida de ejemplo

---

## 1. Preparación (5 minutos)

**Qué tener abierto**

| Qué | Dónde | Para qué |
|---|---|---|
| Registro de negocio | http://localhost:3000/register | Paso A |
| Login del dueño | http://localhost:3000/login | Paso B y E |
| Login del superadmin | http://localhost:3000/admin/login | Pasos A y H (la contraseña está en `database/docs/PASSWORDS.md`; el usuario es `handel.enriquez@citari.admin`) |
| Página pública del negocio | http://localhost:3000/book/{slug} | Pasos C y G |
| Seguimiento con código | http://localhost:3000/track/{código} | Pasos D y F |
| Documentación de la API | http://localhost:8000/docs | Mostrar los endpoints si preguntan |
| SQL Developer, conexión `CITARI_DEV` | dos hojas: una normal y una "sin compartir" (Ctrl+Shift+N) | Todas las consultas y las dos ventanas de concurrencia |
| SQL Developer, conexión `ADMIN` | una hoja | Solo el monitoreo de la sección de concurrencia |
| El script | `database/oracle/api-dev/demo/verificacion-demo.sql` | Cambia los `DEFINE` del inicio (`slug`, `codigo`, `codigo2`, `codigo3`, `bloque3` y `bloque`) |

Comprobación rápida antes de empezar: abre http://localhost:8000/docs y http://localhost:3000. Si ambos cargan, el stack está arriba.

**Conteos iniciales (consulta 0.1).** Córrela antes del paso A y guarda la salida. Al terminar, vuelve a correrla: la diferencia es todo lo que creó la demo.

```sql
SELECT 'dominios' AS tabla, COUNT(*) AS filas FROM dominios
UNION ALL SELECT 'duenos_de_dominios', COUNT(*) FROM duenos_de_dominios
UNION ALL SELECT 'localidades', COUNT(*) FROM localidades
UNION ALL SELECT 'servicios', COUNT(*) FROM servicios
UNION ALL SELECT 'bloques_de_disponibilidad', COUNT(*) FROM bloques_de_disponibilidad
UNION ALL SELECT 'clientes', COUNT(*) FROM clientes
UNION ALL SELECT 'reservaciones', COUNT(*) FROM reservaciones
UNION ALL SELECT 'codigos_de_rastreos', COUNT(*) FROM codigos_de_rastreos
UNION ALL SELECT 'registros', COUNT(*) FROM registros;
```

Salida real de la corrida (antes, y después de los pasos A a G; el paso H no cambia conteos). Los valores "antes" de localidades y servicios se calcularon restando lo creado; los demás se midieron antes de empezar:

| tabla | antes | después | diferencia |
|---|---|---|---|
| dominios | 64 | 65 | +1 |
| duenos_de_dominios | 64 | 65 | +1 |
| localidades | 50 | 51 | +1 |
| servicios | 51 | 52 | +1 |
| bloques_de_disponibilidad | 136 | 144 | +8 |
| clientes | 112 | 116 | +4 |
| reservaciones | 96 | 100 | +4 |
| codigos_de_rastreos | 96 | 100 | +4 |
| registros | 136 | 144 | +8 |

La consulta 0.2 lista las 33 piezas de lógica (6 funciones, 13 procedimientos, 7 triggers, 7 vistas) y su estado. Todas deben salir `VALID`.

**Qué decir:** "La regla de negocio vive en la base de datos. La API solo orquesta. Lo que voy a mostrar es qué filas cambia cada acción y qué objeto de la base las escribió."

---

## 2. Paso A: registrar el negocio y activarlo

| | |
|---|---|
| Rol | Dueño (registro) y superadmin (activación) |
| URL | http://localhost:3000/register y luego http://localhost:3000/admin/tenants |

**Qué hacer en la pantalla** (`/register`, `apps/frontend/app/register/page.tsx:145-210`)

| Campo | Valor de ejemplo |
|---|---|
| Nombre del negocio | Spa Demo 29 oct 2026 |
| Tipo de negocio | Spa |
| Slug público | spa-demo-20261029 (escríbelo tú; si lo dejas automático saldría `spa-demo-29-oct-2026`) |
| Correo del negocio | info@spademo-cr.com |
| Nombre | Valeria |
| Apellido | Mora Jiménez |
| Correo del responsable | valeria.mora.20261029@spademo-cr.com |
| Contraseña y confirmación | una de 8 o más caracteres |
| Teléfono | 2222-3344 |

Aparece "Solicitud enviada". Si intentas entrar en `/login` con ese usuario, la API responde 403: "El dominio de este negocio esta en estado 'pendiente' y no puede iniciar sesion hasta que un superadmin lo active." Y `GET /public/spa-demo-20261029` responde 404.

Luego, como superadmin en `/admin/tenants`, localiza el negocio con estado Pendiente y pulsa **Activar**.

**Qué pasa en el backend**

1. `POST /api/v1/auth/register-owner` (`routers/auth.py:53-71`) hashea la contraseña con bcrypt y llama a `AuthService.register_owner` (`services/auth_service.py:128`).
2. Ese servicio llama dos procedimientos, cada uno con su propio commit (`db.py:301`): `sp_crear_dominio` (`SP:11-51`) inserta en `dominios` con estado `pendiente` y el correo en `dominios_correos`; `sp_crear_dueno` (`SP:55-82`) inserta en `duenos_de_dominios` (el apellido se separa en `apellido_1` y `apellido_2`, `services/auth_service.py:41-48`), `duenos_de_dominios_correos` y `duenos_de_dominios_telefonos`.
3. Activar: `POST /api/v1/admin/tenants/65/activate` (`routers/admin.py:58-64`) → `tenant_repository.py:189-199` → `sp_activar_dominio` (`SP:86-106`), que cambia `dominio_estado_id` a `activo`.
4. Trigger: `tr_dominios_actualizado_en` (`TR:62`, BEFORE UPDATE) refresca `actualizado_en`.
5. No hay triggers de auditoría para dominios ni dueños: `registros` no recibe nada (consulta A4).

**Consultas de verificación** (sección A del script)

```sql
SELECT d.dominio_id, d.nombre, d.slug, ed.nombre AS estado, d.activo,
       fn_dominio_activo(d.dominio_id) AS dominio_activo,
       d.creado_en, d.actualizado_en
  FROM dominios d
  JOIN estados_dominios ed ON ed.dominio_estado_id = d.dominio_estado_id
 WHERE d.slug = '&&slug';
```

```sql
SELECT o.dueno_id, o.dominio_id, o.nombre, o.apellido_1, o.apellido_2,
       SUBSTR(o.contrasena_encriptada, 1, 7) AS hash_inicio,
       LENGTH(o.contrasena_encriptada) AS largo_hash, o.activo,
       (SELECT LISTAGG(c.correo, ',') WITHIN GROUP (ORDER BY c.dueno_correo_id) FROM duenos_de_dominios_correos c WHERE c.dueno_id = o.dueno_id) AS correos,
       (SELECT LISTAGG(t.telefono, ',') WITHIN GROUP (ORDER BY t.dueno_telefono_id) FROM duenos_de_dominios_telefonos t WHERE t.dueno_id = o.dueno_id) AS telefonos
  FROM duenos_de_dominios o JOIN dominios d ON d.dominio_id = o.dominio_id
 WHERE d.slug = '&&slug';
```

```sql
SELECT COUNT(*) AS filas_en_registros_de_dominios
  FROM registros
 WHERE dominio_id = (SELECT dominio_id FROM dominios WHERE slug = '&&slug')
   AND nombre_entidad <> 'reservaciones';
```

**Resultado esperado** (salida real, abreviada)

Antes de activar (A1, ejecutada justo después del registro):

```
dominio_id | nombre               | slug              | estado    | activo | dominio_activo | creado_en                  | actualizado_en
65         | Spa Demo 29 oct 2026 | spa-demo-20261029 | pendiente | 1      | 0              | 2026-10-30 01:44:05.302086 | 2026-10-30 01:44:05.302086
```

Después de activar y configurar el negocio (A1, al final de la corrida; `actualizado_en` ya es mayor que `creado_en`):

```
65 | Spa Demo 29 oct 2026 | spa-demo-20261029 | activo | 1 | **RESUELTO.** `fn_generar_codigo_rastreo` usa `DBMS_CRYPTO.RANDOMBYTES(6)` (probado en Oracle local: 1000 codigos, 1000 distintos). PENDIENTE en ADB: Handel debe ejecutar como ADMIN `GRANT EXECUTE ON SYS.DBMS_CRYPTO TO CITARI_DEV;` y luego aplicar `03-funciones.sql` como CITARI_DEV (`@database/oracle/api-dev/03-funciones.sql`, o ejecutar el bloque de la funcion 1). Original: 1 | 2026-10-30 01:44:05.302086 | 2026-10-30 01:44:43.169284
```

A3 (el dueño):

```
dueno_id | dominio_id | nombre  | apellido_1 | apellido_2 | hash_inicio | largo_hash | activo | correos                              | telefonos
65       | 65         | Valeria | Mora       | Jiménez    | $2b$12$     | 60         | 1      | valeria.mora.20261029@spademo-cr.com | 2222-3344
```

A4: `filas_en_registros_de_dominios = 0`.

**Qué explicar (1 o 2 frases):** "Todo negocio nace `pendiente` y un superadmin lo activa: `fn_dominio_activo` solo devuelve 1 si el estado es `activo`, y de eso depende que el negocio pueda iniciar sesión y recibir reservas. La contraseña nunca se guarda en claro, es un hash bcrypt de 60 caracteres. Multi-tenant: cada negocio se identifica por un `slug` único (`uq_dominios_slug`)."

**Para estar atento:** el registro hace dos commits (dominio y luego dueño). Si fallara el segundo quedaría un dominio sin dueño; está documentado en `docs/workflow-aplicacion.md` sección 5.4. Además, el teléfono del formulario de registro se guarda en el dueño, no en el negocio (ver sección 11).

---

## 3. Paso B: configurar el negocio

| | |
|---|---|
| Rol | Dueño |
| URL | http://localhost:3000/login, luego `/settings/business`, `/locations`, `/service-categories`, `/services`, `/availability` |

**Qué hacer en la pantalla**

1. **Configuración del negocio** (`/settings/business`, `app/settings/business/page.tsx:90-126`)

| Campo | Valor de ejemplo |
|---|---|
| Nombre | Spa Demo 29 oct 2026 |
| Correo | reservas@spademo-cr.com |
| Teléfono | 2288-5566 |
| Descripción | Spa urbano en Escazú con masajes terapéuticos, faciales y tratamientos de relajación. Atendemos con cita previa de lunes a sábado. |
| Mensaje público | Pura vida! Reserva tu espacio de relajación y recibe tu código para consultar o cambiar tu cita. |
| URL del logo | https://spademo-cr.com/img/logo-spa-demo.png |

2. **Sede** (`/locations`, `components/admin/LocationsManager.tsx:222-252`)

| Campo | Valor de ejemplo |
|---|---|
| Nombre | Sede Escazú Centro |
| Provincia | San José |
| Cantón | Escazú |
| Distrito | San Rafael |
| Código postal | 10203 |
| Teléfono | 2288-5577 |
| Tipo | Principal |

3. **Categoría** (`/service-categories`, `CategoriesManager.tsx:195-205`): nombre "Masajes", descripción "Masajes terapéuticos y de relajación para aliviar tensión muscular."

4. **Servicios** (`/services`, `ServicesManager.tsx:219-249`)

| Campo | Servicio 1 | Servicio 2 |
|---|---|---|
| Nombre | Masaje relajante 60 min | Masaje descontracturante 45 min |
| Categoría | Masajes | Masajes |
| Descripción | Masaje de cuerpo completo con aceites esenciales para relajar y soltar tensión. | Trabajo focalizado en cuello, hombros y espalda para aliviar contracturas. |
| Duración | 60 | 45 |
| Precio informativo | 28000 | 24000 |
| Mostrar precio | Sí | No |

5. **Horario y turnos** (`/availability`, `AvailabilityManager.tsx:281-345`): sede "Sede Escazú Centro"; lunes a viernes 09:00 a 17:00, sábado 09:00 a 13:00, domingo cerrado; duración del turno 60 min, descanso 0, y "Guardar y generar turnos".

Nota sobre los turnos de la corrida: la pantalla solo abre reservas para 1 semana, 2 semanas o 1 mes desde hoy (`AvailabilityManager.tsx:30-34`). Para que los datos de ejemplo no dependan del día, mi corrida creó 8 turnos de enero de 2027 llamando al mismo endpoint que usa la pantalla (`POST /availability-blocks`). El día de la demo, la pantalla generará turnos de los próximos días y los ids serán otros.

**Qué pasa en el backend**

| Acción | Endpoint → servicio o repositorio → SQL |
|---|---|
| Perfil del negocio | `PATCH /tenant/current` (`routers/tenant.py:35`) → `tenant_repository.py:210` (`update_tenant`): `UPDATE dominios` directo, y el correo y el teléfono van por upsert a `dominios_correos` y `dominios_telefonos`. Trigger `tr_dominios_actualizado_en` (`TR:62`). |
| Sede | `POST /locations` (`routers/locations.py:49`) → `location_repository.py:31`: INSERT en `direcciones` (provincia, cantón, distrito, código postal), INSERT en `localidades` con `direccion_id`, INSERT en `localidades_telefonos`. No usa procedimiento. |
| Categoría | `POST /service-categories` (`routers/service_categories.py:53`) → `service_category_repository.py:20`: INSERT en `categorias_servicios`. |
| Servicio | `POST /services` (`routers/services.py:52`) → `service_repository.py:19` → `sp_crear_servicio` (`SP:134-162`), que valida que la categoría sea del mismo dominio (`-20023`). |
| Horario | `PUT /business-hours` (`routers/business_hours.py:35`) → `business_hours_repository.py:39` (`replace_week`): reemplaza la semana completa de esa sede en `horarios`. |
| Turnos | `POST /availability-blocks` (`routers/availability_blocks.py:58-77`) → `services/availability_service.py:16-22` → `sp_crear_bloque_disponibilidad` (`SP:207-246`): valida dominio y sede, que inicio sea menor que fin, y que no se solape con otro bloque activo de la misma sede (`SP:232-239`, error `-20041`, HTTP 409). El front manda 4 peticiones en paralelo (`AvailabilityManager.tsx:197-210`). |

**Consultas de verificación** (sección B del script)

```sql
SELECT d.dominio_id, d.nombre, DBMS_LOB.SUBSTR(d.descripcion, 60, 1) AS descripcion,
       d.mensaje_publico, d.logo_url, d.actualizado_en
  FROM dominios d WHERE d.slug = '&&slug';
```

```sql
SELECT l.localidad_id, l.nombre, l.principal, l.activo,
       a.direccion_id, a.provincia, a.canton, a.distrito, a.codigo_postal,
       (SELECT LISTAGG(t.telefono, ',') WITHIN GROUP (ORDER BY t.localidad_telefono_id)
          FROM localidades_telefonos t WHERE t.localidad_id = l.localidad_id) AS telefonos
  FROM localidades l
  JOIN direcciones a ON a.direccion_id = l.direccion_id
  JOIN dominios d ON d.dominio_id = l.dominio_id
 WHERE d.slug = '&&slug';
```

```sql
SELECT s.servicio_id, c.nombre AS categoria, s.nombre, DBMS_LOB.SUBSTR(s.descripcion, 40, 1) AS descripcion,
       s.duracion_minutos, s.precio, s.mostrar_precio, s.activo
  FROM servicios s
  JOIN categorias_servicios c ON c.categoria_id = s.categoria_id
  JOIN dominios d ON d.dominio_id = s.dominio_id
 WHERE d.slug = '&&slug'
 ORDER BY s.servicio_id;
```

```sql
SELECT servicio_id, nombre, categoria_nombre, duracion_minutos, precio, mostrar_precio
  FROM v_servicios_publicos WHERE dominio_slug = '&&slug' ORDER BY servicio_id;
```

```sql
SELECT h.dia_semana, h.hora_apertura, h.hora_cerrado, h.cerrado
  FROM horarios h JOIN dominios d ON d.dominio_id = h.dominio_id
 WHERE d.slug = '&&slug' ORDER BY h.dia_semana;
```

```sql
SELECT b.bloque_disponibilidad_id AS bloque_id, b.fecha_de_bloque,
       TO_CHAR(b.fecha_inicio, 'HH24:MI') AS inicio, TO_CHAR(b.fecha_final, 'HH24:MI') AS fin,
       b.activo, fn_bloque_disponible(b.bloque_disponibilidad_id) AS disponible
  FROM bloques_de_disponibilidad b JOIN dominios d ON d.dominio_id = b.dominio_id
 WHERE d.slug = '&&slug' ORDER BY b.fecha_inicio;
```

**Resultado esperado** (salida real, abreviada)

B1 (el perfil; descripción y mensaje cortados por el ancho):

```
dominio_id | nombre               | descripcion                            | mensaje_publico                  | logo_url                                     | actualizado_en
65         | Spa Demo 29 oct 2026 | Spa urbano en Escazú con masajes ter...| Pura vida! Reserva tu espacio... | https://spademo-cr.com/img/logo-spa-demo.png | 2026-10-30 01:44:43.169284
```

B2 (no se muestra en la lista, está en el script): el correo quedó `reservas@spademo-cr.com`, porque el PATCH reemplazó el `info@spademo-cr.com` del registro, y el teléfono `2288-5566` entró en `dominios_telefonos`.

B3 (sede con su dirección):

```
localidad_id | nombre             | principal | activo | direccion_id | provincia | canton | distrito   | codigo_postal | telefonos
51           | Sede Escazú Centro | 1         | 1      | 51           | San José  | Escazú | San Rafael | 10203         | 2288-5577
```

B4 y B5 (servicios; el público no ve el precio del segundo):

```
B4: 51 | Masajes | Masaje relajante 60 min         | ... | 60 | 28000 | 1 | 1
    52 | Masajes | Masaje descontracturante 45 min | ... | 45 | 24000 | 0 | 1
B5: 51 | Masaje relajante 60 min         | Masajes | 60 | 28000 | 1
    52 | Masaje descontracturante 45 min | Masajes | 45 |       | 0
```

B6: siete filas, `dia_semana` 0 (domingo) con `cerrado = 1` y sin horas, 1 a 5 de 09:00 a 17:00, 6 de 09:00 a 13:00.

B7 (ocho turnos; todos nacen con `activo = 1`; si la corres después del paso C, el 137 aparecerá con `activo = 0` y `disponible = 0`):

```
bloque_id | fecha_de_bloque     | inicio | fin   | activo | disponible
137       | 2027-01-11 00:00:00 | 09:00  | 10:00 | 1      | 1
138       | 2027-01-11 00:00:00 | 10:00  | 11:00 | 1      | 1
...
144       | 2027-01-13 00:00:00 | 10:00  | 11:00 | 1      | 1
```

Si intentas un turno que se solapa (por ejemplo 09:30 a 10:30 el mismo día), la API responde 409: "El bloque se solapa con un bloque activo existente en la misma localidad."

**Qué explicar:** "Aquí se ve la integridad referencial y el aislamiento por tenant: la categoría, el servicio, la sede y el turno llevan `dominio_id`, y los procedimientos validan que pertenezcan al mismo negocio. La dirección vive en su propia tabla `direcciones` (normalización), y los teléfonos y correos son tablas hijas 1:N. `tr_dominios_actualizado_en` mantiene la columna de auditoría sin que la aplicación se acuerde."

---

## 4. Paso C: el cliente reserva

| | |
|---|---|
| Rol | Cliente final, sin cuenta |
| URL | http://localhost:3000/book/spa-demo-20261029 |

**Qué hacer en la pantalla:** elige el servicio "Masaje relajante 60 min", el día 11 de enero de 2027 y el turno de 09:00 (`/book/{slug}/datetime`), y completa los datos en `/book/{slug}/customer` (`components/booking/CustomerStep.tsx:99-131`):

| Campo | Valor de ejemplo |
|---|---|
| Nombre | Andrea |
| Apellido | Vargas Solano (dos apellidos en el mismo campo) |
| Correo electrónico | andrea.vargas@gmail.com |
| Teléfono | 8845-1290 |
| Notas opcionales | Es mi primera vez en un spa. Prefiero presión suave y sin aromas fuertes. |

Pulsa "Confirmar reserva". La pantalla de confirmación muestra el código de rastreo: `CITARI-Z7W7KW` en la corrida.

**Qué pasa en el backend**

1. `POST /api/v1/public/spa-demo-20261029/bookings` (`routers/public.py:68-84`). Verifica que el negocio esté activo (`public.py:32-39`, 404 si no).
2. `booking_service.py:114-146`: rechaza turnos del pasado (`booking_service.py:102-105`), separa el apellido en dos (`booking_service.py:12`) y llama a `booking_repository.py:218-254`.
3. `sp_crear_reservacion` (`SP:292-416`), todo dentro de una sola transacción: valida datos (`SP:323-327`), dominio activo (`SP:329-341`), servicio y sede del dominio (`SP:343-353`); `sp_crear_cliente` (`SP:250-288`) crea el cliente o reutiliza el que tenga ese correo en el negocio; abre el cursor `FOR UPDATE` sobre el bloque (`SP:317-321`, `SP:373-377`); verifica que esté libre (`SP:387-397`); inserta la reservación en estado `pendiente` (`SP:399-407`); marca el bloque `activo = 0` (`SP:413-415`).
4. Triggers por fila `AFTER INSERT` sobre `reservaciones`: `tr_reservaciones_generar_rastreo` (`TR:9-18`) inserta en `codigos_de_rastreos`; `tr_reservaciones_auditar_insert` (`TR:22-39`) inserta `reserva_creada` en `registros`; el compound trigger `tr_prevenir_doble_reservacion` (`TR:80-109`) cuenta reservas vivas por bloque al final de la sentencia.
5. `exec_sp_output` hace COMMIT (`db.py:301`) y la API lee `v_detalle_reservaciones` para responder 201 con `trackingCode`.

**Consultas de verificación** (sección C del script)

```sql
SELECT c.cliente_id, c.nombre, c.apellido_1, c.apellido_2, c.notas,
       cc.correo, ct.telefono, c.creado_en
  FROM clientes c
  JOIN dominios d ON d.dominio_id = c.dominio_id
  LEFT JOIN clientes_correos cc ON cc.cliente_id = c.cliente_id
  LEFT JOIN clientes_telefonos ct ON ct.cliente_id = c.cliente_id
 WHERE d.slug = '&&slug'
 ORDER BY c.cliente_id;
```

```sql
SELECT r.reserva_id, er.nombre AS estado, r.cliente_id, r.servicio_id, r.localidad_id,
       r.bloque_disponibilidad_id AS bloque_id, r.fecha_inicio, r.fecha_final,
       r.nota_cliente, r.nota_interna, r.creado_en, r.actualizado_en
  FROM reservaciones r
  JOIN estados_reservaciones er ON er.estado_reservacion_id = r.estado_reservacion_id
  JOIN dominios d ON d.dominio_id = r.dominio_id
 WHERE d.slug = '&&slug'
 ORDER BY r.reserva_id;
```

```sql
SELECT cr.codigo_de_rastreo_id, cr.reserva_id, cr.codigo_rastreo, cr.expira_en, cr.activo, cr.creado_en,
       ROUND(CAST(cr.expira_en AS DATE) - CAST(cr.creado_en AS DATE)) AS dias_de_vigencia
  FROM codigos_de_rastreos cr
  JOIN reservaciones r ON r.reserva_id = cr.reserva_id
  JOIN dominios d ON d.dominio_id = r.dominio_id
 WHERE d.slug = '&&slug'
 ORDER BY cr.reserva_id;
```

```sql
SELECT g.registro_id, g.accion, g.nombre_entidad, g.entidad_id, g.dueno_id, g.superadmin_id,
       g.valor_anterior, g.nuevo_valor, g.creado_en
  FROM registros g JOIN dominios d ON d.dominio_id = g.dominio_id
 WHERE d.slug = '&&slug'
 ORDER BY g.registro_id;
```

```sql
SELECT e.bloque_id, TO_CHAR(e.fecha_inicio, 'YYYY-MM-DD HH24:MI') AS inicio, e.bloque_activo, e.reservado, e.reserva_id,
       fn_bloque_disponible(e.bloque_id) AS disponible, b.creado_en, b.actualizado_en
  FROM v_estado_disponibilidad e
  JOIN bloques_de_disponibilidad b ON b.bloque_disponibilidad_id = e.bloque_id
 WHERE e.dominio_slug = '&&slug'
 ORDER BY e.fecha_inicio;
```

```sql
SELECT v.reserva_id, v.codigo_rastreo, v.cliente_nombre, v.cliente_correo, v.servicio_nombre,
       v.duracion_minutos AS min_servicio, fn_duracion_reservacion(v.reserva_id) AS min_turno,
       v.localidad_nombre, v.estado, v.fecha_inicio, v.nota_cliente
  FROM v_detalle_reservaciones v
 WHERE v.dominio_slug = '&&slug'
 ORDER BY v.reserva_id;
```

**Resultado esperado** (salida real, corrida con la reserva de Andrea; en las demás líneas verás las reservas posteriores)

C1 (el cliente, con los dos apellidos separados y `notas` vacío):

```
cliente_id | nombre | apellido_1 | apellido_2 | notas | correo                  | telefono  | creado_en
186        | Andrea | Vargas     | Solano     |       | andrea.vargas@gmail.com | 8845-1290 | 2026-10-30 01:45:12.720783
```

C2 (la reservación; `nota_interna` vacía):

```
reserva_id | estado    | cliente_id | servicio_id | localidad_id | bloque_id | fecha_inicio        | fecha_final         | nota_cliente                  | nota_interna
97         | pendiente | 186        | 51          | 51           | 137       | 2027-01-11 09:00:00 | 2027-01-11 10:00:00 | Es mi primera vez en un spa...|
```

C3 (código escrito por el trigger, vigencia de 30 días):

```
codigo_de_rastreo_id | reserva_id | codigo_rastreo | expira_en                  | activo | creado_en                  | dias_de_vigencia
97                   | 97         | CITARI-Z7W7KW  | 2026-11-29 01:45:12.723989 | 1      | 2026-10-30 01:45:12.724586 | 30
```

C4 (auditoría escrita por trigger; `dueno_id` y `superadmin_id` quedan nulos):

```
registro_id | accion         | nombre_entidad | entidad_id | dueno_id | superadmin_id | nuevo_valor
137         | reserva_creada | reservaciones  | 97         |          |               | estado=pendiente, fecha_inicio=2027-01-11 09:00:00, fecha_final=2027-01-11 10:00:00
```

C5 (el bloque 137 quedó ocupado; el resto sigue libre; `actualizado_en` del 137 cambió):

```
bloque_id | inicio           | bloque_activo | reservado | reserva_id | disponible | creado_en                  | actualizado_en
137       | 2027-01-11 09:00 | 0             | 1         | 97         | 0          | 2026-10-30 01:44:54.713501 | 2026-10-30 01:45:12.724966
138       | 2027-01-11 10:00 | 1             | 0         |            | 1          | 2026-10-30 01:44:54.982931 | 2026-10-30 01:44:54.982931
```

C6 (la vista que consulta el cliente; `fn_duracion_reservacion` mide el turno):

```
reserva_id | codigo_rastreo | cliente_nombre       | cliente_correo          | servicio_nombre         | min_servicio | min_turno | estado    | fecha_inicio
97         | CITARI-Z7W7KW  | Andrea Vargas Solano | andrea.vargas@gmail.com | Masaje relajante 60 min | 60           | 60        | pendiente | 2027-01-11 09:00:00
```

**Qué explicar:** "Una sola transacción escribe cliente, reservación, código de rastreo, bitácora y bloque ocupado: o entra todo o no entra nada. El código no lo inventa la aplicación, lo genera un trigger. Y el bloque se marca ocupado dentro de la misma transacción, bajo un lock de fila, que es lo que evita la doble reserva (lo mostramos en el paso G y en la sección de concurrencia)."

---

## 5. Paso D: consultar por código y reagendar

| | |
|---|---|
| Rol | Cliente final |
| URL | http://localhost:3000/track/CITARI-Z7W7KW y luego `/track/CITARI-Z7W7KW/reschedule` |

**Qué hacer en la pantalla:** escribe o abre el código, muestra el detalle (estado Pendiente, fecha, servicio, sede). Pulsa "Reagendar" (`app/track/[code]/page.tsx:85`) y elige el turno de las 11:00 del 11 de enero (bloque 139).

**Qué pasa en el backend**

1. Consulta: `GET /api/v1/track/{code}` (`routers/track.py:17-22`) → `booking_service.py:149-175` hace `SELECT` en `v_detalle_reservaciones` por `codigo_rastreo` y valida que el código esté activo y vigente (`booking_service.py:177-194`). Un código inexistente, inactivo o vencido responde 404 igual, para no revelar que existió.
2. Reagendar: `POST /api/v1/track/{code}/reschedule` con `{ newAvailabilityBlockId: 139 }` (`routers/track.py:29-36`) → la API verifica que el turno nuevo no sea del pasado → `sp_reagendar_reservacion` (`SP:487-569`): bloquea el bloque nuevo con `FOR UPDATE` (`SP:503-507`, abierto en `SP:526`), valida que esté libre (`SP:540-550`), actualiza la reserva al bloque nuevo y estado `reagendada` (`SP:553-564`) y marca el bloque nuevo `activo = 0` (`SP:566-568`).
3. Triggers: `tr_liberar_bloque_al_cancelar` (`TR:115-140`, BEFORE UPDATE por fila) detecta que cambió el bloque y devuelve el bloque anterior a `activo = 1` (`TR:134-139`); `tr_reservaciones_auditar_update` (`TR:43-58`) registra pendiente a reagendada.

**Consultas de verificación** (sección D del script)

```sql
SELECT v.reserva_id, v.codigo_rastreo, v.cliente_nombre, v.servicio_nombre, v.estado,
       v.fecha_inicio, v.fecha_final, v.localidad_nombre
  FROM v_detalle_reservaciones v
 WHERE v.codigo_rastreo = '&&codigo';
```

```sql
SELECT r.reserva_id, er.nombre AS estado, r.bloque_disponibilidad_id AS bloque_id,
       r.fecha_inicio, r.fecha_final, r.creado_en, r.actualizado_en, cr.codigo_rastreo
  FROM reservaciones r
  JOIN estados_reservaciones er ON er.estado_reservacion_id = r.estado_reservacion_id
  JOIN codigos_de_rastreos cr ON cr.reserva_id = r.reserva_id
 WHERE cr.codigo_rastreo = '&&codigo';
```

```sql
SELECT e.bloque_id, TO_CHAR(e.fecha_inicio, 'YYYY-MM-DD HH24:MI') AS inicio, e.bloque_activo, e.reservado, e.reserva_id,
       fn_bloque_disponible(e.bloque_id) AS disponible, b.actualizado_en
  FROM v_estado_disponibilidad e
  JOIN bloques_de_disponibilidad b ON b.bloque_disponibilidad_id = e.bloque_id
 WHERE e.dominio_slug = '&&slug'
 ORDER BY e.fecha_inicio
 FETCH FIRST 6 ROWS ONLY;
```

```sql
SELECT g.registro_id, g.accion, g.entidad_id AS reserva_id, g.valor_anterior, g.nuevo_valor, g.creado_en
  FROM registros g
  JOIN codigos_de_rastreos cr ON cr.reserva_id = g.entidad_id
 WHERE g.nombre_entidad = 'reservaciones' AND cr.codigo_rastreo = '&&codigo'
 ORDER BY g.registro_id;
```

```sql
SELECT r.bloque_disponibilidad_id AS bloque_id, COUNT(*) AS reservas_vivas
  FROM reservaciones r
  JOIN estados_reservaciones er ON er.estado_reservacion_id = r.estado_reservacion_id
  JOIN dominios d ON d.dominio_id = r.dominio_id
 WHERE d.slug = '&&slug' AND er.nombre <> 'cancelada' AND r.bloque_disponibilidad_id IS NOT NULL
 GROUP BY r.bloque_disponibilidad_id
HAVING COUNT(*) > 1;
```

**Resultado esperado** (salida real, ejecutada después de reagendar; el GET inicial devolvió `status: pending`, 09:00 a 10:00)

D1 y D2:

```
reserva_id | codigo_rastreo | cliente_nombre       | servicio_nombre         | estado     | fecha_inicio        | fecha_final
97         | CITARI-Z7W7KW  | Andrea Vargas Solano | Masaje relajante 60 min | reagendada | 2027-01-11 11:00:00 | 2027-01-11 12:00:00

reserva_id | estado     | bloque_id | creado_en                  | actualizado_en             | codigo_rastreo
97         | reagendada | 139       | 2026-10-30 01:45:12.723989 | 2026-10-30 01:47:30.043033 | CITARI-Z7W7KW
```

D3 (el bloque 137 volvió a quedar libre por el trigger; el 139 quedó ocupado por el procedimiento):

```
bloque_id | inicio           | bloque_activo | reservado | reserva_id | disponible | actualizado_en
137       | 2027-01-11 09:00 | 1             | 0         |            | 1          | 2026-10-30 01:47:30.043173
139       | 2027-01-11 11:00 | 0             | 1         | 97         | 0          | 2026-10-30 01:47:30.043838
```

D4 (bitácora):

```
registro_id | accion              | reserva_id | valor_anterior | nuevo_valor
137         | reserva_creada      | 97         |                | estado=pendiente, fecha_inicio=...
138         | reserva_actualizada | 97         | pendiente      | reagendada
```

D5: 0 filas (ningún bloque tiene más de una reserva viva).

**Qué explicar:** "El código es la credencial del cliente, no necesita cuenta. Reagendar toca dos bloques en la misma transacción: toma el lock del nuevo y el trigger libera el viejo. Si algo falla, ninguno de los dos cambia. Y la reserva conserva su código y su historial: solo cambió de turno y de estado."

---

## 6. Paso E: segunda reserva, el dueño la confirma y la completa

| | |
|---|---|
| Rol | Cliente (reserva) y dueño (confirma y completa) |
| URL | http://localhost:3000/book/spa-demo-20261029 y luego http://localhost:3000/bookings |

**Qué hacer en la pantalla**

1. Como cliente: servicio "Masaje descontracturante 45 min", turno de las 10:00 del 11 de enero (bloque 138) y estos datos:

| Campo | Valor de ejemplo |
|---|---|
| Nombre | Diego |
| Apellido | Ramírez Cordero |
| Correo electrónico | diego.ramirez@hotmail.com |
| Teléfono | +506 7012-3344 |
| Notas opcionales | Tengo una contractura en el hombro derecho por trabajar en computadora. |

El código de la corrida fue `CITARI-Z7W7KX`.

2. Como dueño, en `/bookings`: en la fila de Diego pulsa **Confirmar** y después **Completar** (`components/admin/BookingsManager.tsx:71`).

**Qué pasa en el backend**

1. Reserva: igual que en el paso C (`SP:292-416` y triggers).
2. Confirmar: `POST /api/v1/bookings/98/confirm` (`routers/bookings.py:81-88`). El `dominio_id` sale del JWT, nunca del request (`deps.py:52-65`). `sp_confirmar_reservacion` (`SP:420-448`) acepta solo estado `pendiente` o `reagendada` (`SP:440`).
3. Completar: `POST /api/v1/bookings/98/complete` (`routers/bookings.py:99-106`) → `sp_completar_reservacion` (`SP:573-598`), solo desde `confirmada` (`SP:590`).
4. Cada UPDATE dispara `tr_reservaciones_auditar_update` (`TR:43-58`), que solo escribe si el estado cambió (cláusula `WHEN`, `TR:46`).
5. Si el estado no corresponde, la base lanza `-20003` y la API responde 400.

**Consultas de verificación** (sección E del script; E2 se corre dos veces, después de confirmar y después de completar)

```sql
SELECT c.cliente_id, c.nombre, c.apellido_1, c.apellido_2, cc.correo, ct.telefono
  FROM clientes c
  JOIN dominios d ON d.dominio_id = c.dominio_id
  JOIN clientes_correos cc ON cc.cliente_id = c.cliente_id
  JOIN clientes_telefonos ct ON ct.cliente_id = c.cliente_id
 WHERE d.slug = '&&slug'
 ORDER BY c.cliente_id;
```

```sql
SELECT r.reserva_id, er.nombre AS estado, r.bloque_disponibilidad_id AS bloque_id,
       r.creado_en, r.actualizado_en, cr.codigo_rastreo
  FROM reservaciones r
  JOIN estados_reservaciones er ON er.estado_reservacion_id = r.estado_reservacion_id
  JOIN codigos_de_rastreos cr ON cr.reserva_id = r.reserva_id
 WHERE cr.codigo_rastreo = '&&codigo2';
```

```sql
SELECT g.registro_id, g.accion, g.valor_anterior, g.nuevo_valor, g.dueno_id, g.creado_en
  FROM registros g
  JOIN codigos_de_rastreos cr ON cr.reserva_id = g.entidad_id
 WHERE g.nombre_entidad = 'reservaciones' AND cr.codigo_rastreo = '&&codigo2'
 ORDER BY g.registro_id;
```

```sql
SELECT v.reserva_id, v.estado, v.servicio_nombre, v.duracion_minutos AS min_servicio,
       fn_duracion_reservacion(v.reserva_id) AS min_turno, v.fecha_inicio, v.fecha_final
  FROM v_detalle_reservaciones v
 WHERE v.codigo_rastreo = '&&codigo2';
```

```sql
SELECT TO_CHAR(a.fecha, 'YYYY-MM-DD') AS fecha, TO_CHAR(a.fecha_inicio, 'HH24:MI') AS inicio,
       a.servicio_nombre, a.cliente_nombre, a.localidad_nombre, a.estado
  FROM v_agenda_diaria a
 WHERE a.dominio_id = (SELECT dominio_id FROM dominios WHERE slug = '&&slug')
 ORDER BY a.fecha_inicio;
```

**Resultado esperado** (salida real)

E2 después de confirmar y después de completar (`actualizado_en` avanza en cada paso):

```
reserva_id | estado     | bloque_id | creado_en                  | actualizado_en             | codigo_rastreo
98         | confirmada | 138       | 2026-10-30 01:47:52.343577 | 2026-10-30 01:47:52.883971 | CITARI-Z7W7KX
98         | completada | 138       | 2026-10-30 01:47:52.343577 | 2026-10-30 01:48:27.041078 | CITARI-Z7W7KX
```

E3 (la bitácora tiene una fila por cada cambio de estado):

```
registro_id | accion              | valor_anterior | nuevo_valor                       | dueno_id
139         | reserva_creada      |                | estado=pendiente, fecha_inicio... |
140         | reserva_actualizada | pendiente      | confirmada                        |
141         | reserva_actualizada | confirmada     | completada                        |
```

E4 (el servicio dura 45 minutos pero el turno reservado dura 60):

```
reserva_id | estado     | servicio_nombre                 | min_servicio | min_turno | fecha_inicio        | fecha_final
98         | completada | Masaje descontracturante 45 min | 45           | 60        | 2027-01-11 10:00:00 | 2027-01-11 11:00:00
```

Pruebas de reglas que se pueden mostrar con `/docs` o en la pantalla:

- Intentar confirmar de nuevo una reserva ya completada: 400 "El estado actual de la reservacion no permite confirmarla."
- Un dueño de OTRO negocio (por ejemplo `adriana.ramirez@email.com`, ver `database/docs/PASSWORDS.md`) que intenta confirmar la reserva 98 recibe 404 "La reservacion no existe o no pertenece al dominio." y no puede ni leerla (`GET /bookings/98` también da 404). Es el aislamiento multi-tenant.

**Qué explicar:** "Es una máquina de estados: pendiente, confirmada, completada. La base impide los saltos inválidos. Cada transición queda en `registros` con el estado anterior y el nuevo, escrita por un trigger, así que ningún camino de la aplicación puede olvidarse de auditar. Fíjense que `dueno_id` queda vacío: hoy se sabe qué cambió y cuándo, pero no quién (ver hallazgos)."

---

## 7. Paso F: la tercera reserva la cancela el cliente

| | |
|---|---|
| Rol | Cliente final |
| URL | http://localhost:3000/book/spa-demo-20261029 y luego `/track/CITARI-Z7W7KY/cancel` |

**Qué hacer en la pantalla:** reserva "Masaje relajante 60 min" a las 14:00 del 11 de enero (bloque 140) con estos datos:

| Campo | Valor de ejemplo |
|---|---|
| Nombre | Lucía |
| Apellido | Fernández Quesada |
| Correo electrónico | lucia.fernandez@gmail.com |
| Teléfono | 6055-2288 |
| Notas opcionales | Reservo para mi mamá, llegamos 10 minutos antes. |

Código de la corrida: `CITARI-Z7W7KY`. Corre F1 y F2 **antes** de cancelar. Después abre `/track/CITARI-Z7W7KY`, pulsa "Cancelar" (`app/track/[code]/page.tsx:89`) y corre F1 a F6 otra vez.

**Qué pasa en el backend**

1. `POST /api/v1/track/CITARI-Z7W7KY/cancel` (`routers/track.py:23-27`) → `booking_service.py:152` → `sp_cancelar_reservacion` (`SP:452-483`): valida el estado (`SP:473`) y solo hace `UPDATE` de la reserva a `cancelada`.
2. `tr_liberar_bloque_al_cancelar` (`TR:115-140`, BEFORE UPDATE por fila): pone el bloque en `activo = 1` y asigna `:NEW.bloque_disponibilidad_id := NULL` (`TR:128-133`). Así se libera la entrada del índice único `ux_reservaciones_bloque` (`TB:354`) y otro cliente puede tomar el turno de inmediato.
3. `tr_reservaciones_auditar_update` (`TR:43-58`) registra pendiente a cancelada.
4. Una segunda cancelación da 400 "El estado actual de la reservacion no permite cancelarla."

**Consultas de verificación** (sección F del script)

```sql
SELECT r.reserva_id, er.nombre AS estado, r.bloque_disponibilidad_id AS bloque_en_reserva,
       r.fecha_inicio, r.actualizado_en
  FROM reservaciones r
  JOIN estados_reservaciones er ON er.estado_reservacion_id = r.estado_reservacion_id
  JOIN codigos_de_rastreos cr ON cr.reserva_id = r.reserva_id
 WHERE cr.codigo_rastreo = '&&codigo3';
```

```sql
SELECT b.bloque_disponibilidad_id AS bloque_id, TO_CHAR(b.fecha_inicio, 'YYYY-MM-DD HH24:MI') AS inicio,
       b.activo, fn_bloque_disponible(b.bloque_disponibilidad_id) AS disponible, b.actualizado_en
  FROM bloques_de_disponibilidad b JOIN dominios d ON d.dominio_id = b.dominio_id
 WHERE d.slug = '&&slug' AND b.bloque_disponibilidad_id = &&bloque3;
```

```sql
SELECT g.registro_id, g.accion, g.valor_anterior, g.nuevo_valor, g.creado_en
  FROM registros g
  JOIN codigos_de_rastreos cr ON cr.reserva_id = g.entidad_id
 WHERE g.nombre_entidad = 'reservaciones' AND cr.codigo_rastreo = '&&codigo3'
 ORDER BY g.registro_id;
```

```sql
SELECT e.bloque_id, TO_CHAR(e.fecha_inicio, 'YYYY-MM-DD HH24:MI') AS inicio, e.bloque_activo, e.reservado, e.reserva_id
  FROM v_estado_disponibilidad e
 WHERE e.dominio_slug = '&&slug'
 ORDER BY e.fecha_inicio;
```

```sql
SELECT total_reservaciones, reservaciones_pendientes, reservaciones_confirmadas, reservaciones_canceladas,
       total_clientes, total_servicios_activos, total_localidades_activas
  FROM v_dashboard_dominio WHERE dominio_id = (SELECT dominio_id FROM dominios WHERE slug = '&&slug');
```

**Resultado esperado** (salida real)

F1 y F2 antes de cancelar, y después:

```
Antes:
reserva_id | estado    | bloque_en_reserva | fecha_inicio        | actualizado_en
99         | pendiente | 140               | 2027-01-11 14:00:00 | 2026-10-30 01:48:45.034496
bloque_id | inicio           | activo | disponible | actualizado_en
140       | 2027-01-11 14:00 | 0      | 0          | 2026-10-30 01:48:45.035219

Después:
99         | cancelada |                   | 2027-01-11 14:00:00 | 2026-10-30 01:48:52.654324
140       | 2027-01-11 14:00 | 1      | 1          | 2026-10-30 01:48:52.654549
```

F3:

```
registro_id | accion              | valor_anterior | nuevo_valor
142         | reserva_creada      |                | estado=pendiente, fecha_inicio=2027-01-11 14:00:00, ...
143         | reserva_actualizada | pendiente      | cancelada
```

F6 (después de las cuatro reservas de la corrida, con la carrera del paso G incluida: 4 reservas, 1 pendiente, 0 confirmadas, 1 cancelada; ver hallazgo 4 sobre lo que no cuenta el dashboard):

```
total_reservaciones | reservaciones_pendientes | reservaciones_confirmadas | reservaciones_canceladas | total_clientes
4                   | 1                        | 0                         | 1                        | 4
```

**Qué explicar:** "La reserva cancelada conserva su historial (cliente, servicio, fecha, código) pero suelta el bloque. Es un borrado lógico: nada se elimina. El trigger libera el turno en la misma transacción, así que el turno no queda 'perdido'. Eso es integridad por diseño, no por disciplina de la aplicación."

---

## 8. Paso G: intento de doble reserva (409)

| | |
|---|---|
| Rol | Otro cliente |
| URL | http://localhost:3000/book/spa-demo-20261029 |

**Qué hacer en la pantalla:** como cliente, intenta reservar el turno de las 10:00 del 11 de enero (bloque 138), que ya tiene la reserva de Diego. Si la pantalla ya lo muestra como ocupado, abre la URL con los parámetros directos del turno (`/book/spa-demo-20261029/customer?service=51&block=138&location=51`), o usa `/docs` (`POST /public/{slug}/bookings`) con el cuerpo:

| Campo | Valor de ejemplo |
|---|---|
| serviceId, locationId, availabilityBlockId | 51, 51, 138 |
| Nombre | Sebastián |
| Apellido | Alfaro Rojas |
| Correo electrónico | sebastian.alfaro@gmail.com |
| Teléfono | 7088-1122 |
| Notas | Quiero el mismo turno de las 10:00. |

**Resultado en pantalla:** HTTP 409 y el mensaje "El bloque de disponibilidad ya esta ocupado." (`CustomerStep.tsx:81` muestra `err.detail`).

**Qué pasa en el backend**

1. `sp_crear_reservacion` llega al cursor `FOR UPDATE` (`SP:373-377`), lee `activo = 0` y lanza `RAISE_APPLICATION_ERROR(-20040, ...)` (`SP:387-389`). Antes de eso ya había creado al cliente nuevo (`SP:361-370`).
2. `exec_sp_output` hace `conn.rollback()` y re-lanza (`db.py:304-307`); `oracle_error_handler` (`main.py:66-77`) traduce 20040 a 50040 (`errors.py:140-145`), que cae en el rango de conflicto 409 (`errors.py:50`).
3. Hay tres capas de defensa: el lock `FOR UPDATE`, el índice único `ux_reservaciones_bloque` (`TB:354`) y el compound trigger (`TR:80-109`). Con el turno ya confirmado como ocupado, la respuesta sale de la verificación de `activo`; si dos personas llegan al mismo tiempo, la segunda espera en el lock (sección 10).

**Consultas de verificación** (sección G del script)

```sql
SELECT r.reserva_id, er.nombre AS estado, r.bloque_disponibilidad_id AS bloque_id, cr.codigo_rastreo
  FROM reservaciones r
  JOIN estados_reservaciones er ON er.estado_reservacion_id = r.estado_reservacion_id
  JOIN codigos_de_rastreos cr ON cr.reserva_id = r.reserva_id
  JOIN dominios d ON d.dominio_id = r.dominio_id
 WHERE d.slug = '&&slug'
   AND r.bloque_disponibilidad_id = (SELECT x.bloque_disponibilidad_id FROM reservaciones x
                                      JOIN codigos_de_rastreos k ON k.reserva_id = x.reserva_id
                                     WHERE k.codigo_rastreo = '&&codigo2');
```

```sql
SELECT cc.cliente_id, cc.correo
  FROM clientes_correos cc
 WHERE cc.correo = '&&correo_rechazado';
```

```sql
SELECT 'INDICE' AS tipo, index_name AS nombre, uniqueness AS detalle
  FROM user_indexes WHERE index_name = 'UX_RESERVACIONES_BLOQUE'
UNION ALL
SELECT 'TRIGGER', trigger_name, trigger_type || ' ' || triggering_event
  FROM user_triggers WHERE table_name = 'RESERVACIONES'
 ORDER BY 1, 2;
```

```sql
SELECT cc.correo, r.reserva_id, r.bloque_disponibilidad_id AS bloque_id
  FROM clientes_correos cc
  LEFT JOIN reservaciones r ON r.cliente_id = cc.cliente_id
 WHERE cc.correo IN ('&&correo_a', '&&correo_b');
```

**Resultado esperado** (salida real)

G1: una sola reserva en el turno de las 10:00, la de Diego:

```
reserva_id | estado     | bloque_id | codigo_rastreo
98         | completada | 138       | CITARI-Z7W7KX
```

G2: 0 filas. El cliente "Sebastián" que el procedimiento alcanzó a insertar se deshizo con el rollback. Prueba extra: en la lista de clientes del negocio los ids saltan de 188 a 190, porque el 189 se consumió y se revirtió (las secuencias no se revierten, los datos sí).

G3:

```
tipo    | nombre                           | detalle
INDICE  | UX_RESERVACIONES_BLOQUE          | UNIQUE
TRIGGER | TR_LIBERAR_BLOQUE_AL_CANCELAR    | BEFORE EACH ROW UPDATE
TRIGGER | TR_PREVENIR_DOBLE_RESERVACION    | COMPOUND INSERT OR UPDATE
TRIGGER | TR_RESERVACIONES_AUDITAR_INSERT  | AFTER EACH ROW INSERT
TRIGGER | TR_RESERVACIONES_AUDITAR_UPDATE  | AFTER EACH ROW UPDATE
TRIGGER | TR_RESERVACIONES_GENERAR_RASTREO | AFTER EACH ROW INSERT
```

G4 (extra de la corrida): dos peticiones lanzadas a la vez sobre el turno de las 09:00 del 12 de enero respondieron 201 (código `CITARI-Z7W7KZ`, Carolina) y 409 (Mauricio). Solo existe el cliente ganador:

```
correo                     | reserva_id | bloque_id
carolina.jimenez@gmail.com | 100        | 141
```

**Qué explicar:** "Aquí se ve la atomicidad: el intento fallido no dejó cliente, ni reserva, ni código, ni bitácora. Y la integridad no depende de la interfaz: aunque alguien saltara la API, el índice único impide dos reservas vivas sobre un bloque, y el trigger lo vigila como red de seguridad."

---

## 9. Paso H: el superadmin suspende el negocio y lo reactiva

| | |
|---|---|
| Rol | Superadmin |
| URL | http://localhost:3000/admin/tenants y la página pública http://localhost:3000/book/spa-demo-20261029 |

**Qué hacer en la pantalla:** en `/admin/tenants`, en la fila del Spa Demo pulsa **Suspender** (`components/admin/TenantsManager.tsx:91`). Recarga la página pública: muestra 404. Intenta entrar como dueño: 403. Vuelve a `/admin/tenants` y pulsa **Activar**; la página pública vuelve.

**Qué pasa en el backend**

1. `POST /api/v1/admin/tenants/65/suspend` (`routers/admin.py:66-71`; solo superadmin) → `tenant_repository.py:201-211` → `sp_suspender_dominio` (`SP:110-130`): valida que existan el dominio y el superadmin, y cambia el estado a `suspendido`. `tr_dominios_actualizado_en` mueve `actualizado_en`.
2. `fn_dominio_activo` pasa a 0. De eso dependen: `GET /public/{slug}` responde 404 (`public.py:36-38`), la reserva pública responde 404 "Dominio ... no encontrado o inactivo." (y el procedimiento rechazaría con `-20001`, `SP:337-341`), y el login del dueño responde 403 (`auth_service.py:91`, `:101-111`).
3. Los datos no se tocan: las reservaciones siguen ahí.

**Consultas de verificación** (sección H del script; H1 y H2 se corren tres veces: activo, suspendido y reactivado)

```sql
SELECT d.dominio_id, d.slug, ed.nombre AS estado, d.activo,
       fn_dominio_activo(d.dominio_id) AS dominio_activo, d.actualizado_en
  FROM dominios d JOIN estados_dominios ed ON ed.dominio_estado_id = d.dominio_estado_id
 WHERE d.slug = '&&slug';
```

```sql
SELECT d.dominio_id, d.slug, d.nombre
  FROM dominios d
 WHERE d.slug = '&&slug' AND fn_dominio_activo(d.dominio_id) = 1;
```

```sql
SELECT d.slug, fn_total_reservaciones_por_dominio(d.dominio_id) AS total_reservaciones,
       (SELECT COUNT(*) FROM bloques_de_disponibilidad b WHERE b.dominio_id = d.dominio_id) AS bloques
  FROM dominios d WHERE d.slug = '&&slug';
```

**Resultado esperado** (salida real)

```
H1 suspendido:  65 | spa-demo-20261029 | suspendido | 1 | 0 | 2026-10-30 01:49:44.904028
H2 suspendido:  0 filas
H3 suspendido:  spa-demo-20261029 | 4 | **RESUELTO.** `v_dashboard_dominio` agrega `reservaciones_reagendadas` y `reservaciones_completadas`; aplicada en ADB. Original: 8
H1 reactivado:  65 | spa-demo-20261029 | activo     | 1 | 1 | 2026-10-30 01:49:55.867419
H2 reactivado:  65 | spa-demo-20261029 | Spa Demo 29 oct 2026
```

Respuestas HTTP observadas en la corrida mientras estuvo suspendido: `GET /public/{slug}` 404; `POST /public/{slug}/bookings` 404; login del dueño 403 con el detalle "El dominio de este negocio esta en estado 'suspendido' y no puede iniciar sesion hasta que un superadmin lo active."; reactivado, todo vuelve a 200.

Dos cosas que conviene conocer (ver hallazgos 2 y 3): durante la suspensión, `GET /public/{slug}/services` y `GET /public/{slug}/availability` siguieron respondiendo 200, y un dueño con token ya emitido siguió pudiendo llamar `GET /bookings` hasta que el token expire (60 minutos).

**Qué explicar:** "Suspender es cambiar un estado, no borrar nada. La regla vive en una función de la base (`fn_dominio_activo`) y todas las rutas que importan la consultan. Es el modelo multi-tenant: el superadmin controla el ciclo de vida de cada negocio sin tocar sus datos."

---

## 10. Concurrencia en vivo con dos ventanas

Objetivo: mostrar en vivo que dos sesiones no pueden quedarse con el mismo turno. La ventana 1 toma el lock de la fila del bloque y no hace commit; la ventana 2 intenta reservar el mismo bloque y se queda esperando; desde una conexión `ADMIN` se ve quién bloquea a quién; al hacer ROLLBACK en la ventana 1, la ventana 2 continúa.

**Qué hay que tener listo**

- Un bloque libre. Corre la consulta I6 (`v_estado_disponibilidad`) y elige uno con `reservado = 0` y `bloque_activo = 1`; ponlo en `DEFINE bloque`. En la corrida usé el 143 (13 de enero de 2027, 09:00).
- Ventana 1: la hoja normal de `CITARI_DEV`.
- Ventana 2: una hoja SIN COMPARTIR de `CITARI_DEV` (Ctrl+Shift+N), para que sea otra sesión de base de datos. Si fuera la misma sesión no habría espera, porque un lock no se bloquea a sí mismo.
- Ventana 3: una hoja con la conexión `ADMIN`.

**Qué verifiqué y qué no.** Lo que corrí contra la base: el bloque PL/SQL de la ventana 1 (J1), la consulta J2, la consulta J6, y una prueba de dos sesiones en la que la sesión 2 hizo `SELECT ... FOR UPDATE WAIT 3` sobre el bloque bloqueado por la sesión 1: falló a los 3.2 segundos con `ORA-30006: resource busy; acquire with WAIT timeout expired`, mientras que un `SELECT` normal en la sesión 2 respondió en 0.09 segundos (Oracle no bloquea lecturas). El bloque de la ventana 2 (J3) se compiló sin errores de sintaxis pero no se ejecutó, porque crea datos. Las consultas de monitoreo (J4) requieren privilegios `ADMIN` y no se ejecutaron: se escribieron y se marcan así.

**Paso 1, ventana 1: tomar el lock y no soltarlo (J1)**

```sql
DECLARE
  v_activo bloques_de_disponibilidad.activo%TYPE;
BEGIN
  SELECT activo
    INTO v_activo
    FROM bloques_de_disponibilidad
   WHERE bloque_disponibilidad_id = &&bloque
     FOR UPDATE;
  DBMS_OUTPUT.PUT_LINE('Ventana 1: lock tomado sobre el bloque &&bloque (activo = ' || v_activo || '). No hagas COMMIT todavia.');
END;
/
```

Salida: `Ventana 1: lock tomado sobre el bloque 143 (activo = 1). No hagas COMMIT todavia.` (es el mismo `FOR UPDATE` que ejecuta `sp_crear_reservacion` al abrir su cursor, `SP:317-321` y `SP:373-377`). La transacción sigue abierta. No ejecutes nada más en esa hoja que haga commit.

**Paso 2, ventana 1: una lectura normal no espera (J2)**

```sql
SELECT bloque_disponibilidad_id, activo FROM bloques_de_disponibilidad WHERE bloque_disponibilidad_id = &&bloque;
```

Responde al instante con `activo = 1`: Oracle lee la versión confirmada (MVCC) y los lectores no esperan a los escritores. Solo se frena quien intenta escribir o hacer `FOR UPDATE` en esa fila.

**Paso 3, ventana 2: intentar reservar el mismo bloque (J3)**

```sql
DECLARE
  v_dominio   NUMBER;
  v_servicio  NUMBER;
  v_localidad NUMBER;
  v_reserva   NUMBER;
  v_inicio    TIMESTAMP := SYSTIMESTAMP;
BEGIN
  SELECT dominio_id   INTO v_dominio   FROM dominios WHERE slug = '&&slug';
  SELECT MIN(servicio_id)  INTO v_servicio  FROM servicios   WHERE dominio_id = v_dominio;
  SELECT MIN(localidad_id) INTO v_localidad FROM localidades WHERE dominio_id = v_dominio;
  DBMS_OUTPUT.PUT_LINE('Ventana 2: pidiendo el bloque &&bloque ...');
  sp_crear_reservacion(
    p_dominio_id               => v_dominio,
    p_servicio_id              => v_servicio,
    p_localidad_id             => v_localidad,
    p_bloque_disponibilidad_id => &&bloque,
    p_cliente_nombre           => 'Prueba',
    p_cliente_apellido_1       => 'Concurrencia',
    p_cliente_apellido_2       => 'Demo',
    p_cliente_correo           => 'concurrencia.demo@example.com',
    p_cliente_telefono         => '8000-0000',
    p_nota_cliente             => 'Ventana 2 de la demo de concurrencia',
    p_reserva_id               => v_reserva);
  DBMS_OUTPUT.PUT_LINE('Ventana 2: reserva ' || v_reserva || ' creada despues de esperar '
    || ROUND((CAST(SYSTIMESTAMP AS DATE) - CAST(v_inicio AS DATE)) * 86400) || ' segundos.');
  ROLLBACK;
  DBMS_OUTPUT.PUT_LINE('Ventana 2: ROLLBACK hecho, no quedan datos de prueba.');
EXCEPTION
  WHEN OTHERS THEN
    DBMS_OUTPUT.PUT_LINE('Ventana 2: ' || SQLERRM);
    ROLLBACK;
END;
/
```

La hoja se queda en "Ejecutando...". Está esperando dentro de `OPEN c_bloque` (el `FOR UPDATE` del procedimiento). Esto es lo que vería el segundo cliente: su petición cuelga hasta que el primero termina.

**Paso 4, ventana 3 (ADMIN): ver el bloqueo (J4, no ejecutadas por requerir ADMIN)**

Mientras la ventana 2 espera:

```sql
SELECT s.sid, s.serial# AS serial, s.username, s.status, s.event, s.seconds_in_wait,
       s.blocking_session, s.sql_id
  FROM v$session s
 WHERE s.username = 'CITARI_DEV'
   AND (s.blocking_session IS NOT NULL
        OR s.sid IN (SELECT blocking_session FROM v$session WHERE blocking_session IS NOT NULL))
 ORDER BY s.blocking_session NULLS FIRST;
```

Debe mostrar dos sesiones de `CITARI_DEV`: la de la ventana 2 con `event = 'enq: TX - row lock contention'`, `blocking_session` igual al `sid` de la ventana 1, y `seconds_in_wait` creciendo; y la de la ventana 1 como bloqueadora.

```sql
SELECT l.sid, s.username, l.type, l.lmode, l.request, l.block, l.ctime AS segundos, o.object_name
  FROM v$lock l
  JOIN v$session s ON s.sid = l.sid
  LEFT JOIN dba_objects o ON o.object_id = l.id1 AND l.type = 'TM'
 WHERE s.username = 'CITARI_DEV' AND l.type IN ('TX', 'TM')
 ORDER BY l.block DESC, l.sid;
```

Debe mostrar en la ventana 1 un lock `TX` con `lmode = 6` y `block = 1`, y en la ventana 2 un `TX` con `request = 6` (pide el lock que la ventana 1 tiene). Los `TM` con modo 3 son los locks de tabla en modo fila exclusiva, que no impiden que otras filas se modifiquen.

```sql
SELECT w.sid, w.blocking_session, SUBSTR(q.sql_text, 1, 120) AS sql_text
  FROM v$session w
  JOIN v$sql q ON q.sql_id = w.sql_id AND q.child_number = w.sql_child_number
 WHERE w.blocking_session IS NOT NULL AND w.username = 'CITARI_DEV';
```

Muestra la sentencia que está esperando. Las vistas clásicas de bloqueo (`dba_waiters` y `dba_blockers`, J4.4 del script) existen solo si el administrador ejecutó `catblock.sql`; si no, usa J4.1.

**Paso 5, ventana 1: liberar (J5)**

```sql
ROLLBACK;
```

En el momento del `ROLLBACK`, la ventana 2 termina sola. Con la opción A (rollback) el bloque sigue libre, así que la ventana 2 logra reservar y su propio `ROLLBACK` no deja datos. Salida esperada de la ventana 2: `Ventana 2: reserva NNN creada despues de esperar S segundos.` y `Ventana 2: ROLLBACK hecho, no quedan datos de prueba.`

**Variante "carrera real" (escribe datos).** En la ventana 1 en lugar de J1, llama `sp_crear_reservacion` para otro cliente sobre el mismo bloque sin commit (queda con el lock y con la reserva insertada), lanza la ventana 2, y haz `COMMIT` en la ventana 1. La ventana 2 se desbloquea, relee el bloque con `activo = 0` y falla con `ORA-20040: El bloque de disponibilidad ya esta ocupado.`, que la API traduce a HTTP 409. Esta variante no se ejecutó en la preparación; deja una reserva real que hay que cancelar después con `POST /track/{código}/cancel`. La carrera por la API sí se probó (paso G, consulta G4): dos peticiones simultáneas, un 201 y un 409.

**Verificación posterior (J6)**

```sql
SELECT b.bloque_disponibilidad_id AS bloque_id, b.activo, fn_bloque_disponible(b.bloque_disponibilidad_id) AS disponible,
       (SELECT COUNT(*) FROM reservaciones r WHERE r.bloque_disponibilidad_id = b.bloque_disponibilidad_id) AS reservas_en_bloque,
       (SELECT COUNT(*) FROM clientes_correos WHERE correo = 'concurrencia.demo@example.com') AS clientes_de_prueba
  FROM bloques_de_disponibilidad b
 WHERE b.bloque_disponibilidad_id = &&bloque;
```

Salida real de la corrida con el bloque 143 y todo liberado: `activo = 1`, `disponible = 1`, `reservas_en_bloque = 0`, `clientes_de_prueba = 0`.

**Qué explicar:** "El `SELECT ... FOR UPDATE` es un lock pesimista de fila: lo toma `sp_crear_reservacion` antes de decidir si el turno está libre y lo mantiene hasta el commit. Quien llega después espera en la cola de ese lock, y cuando por fin entra relee el dato confirmado. Con READ COMMITTED solo, los dos habrían leído 'libre'; por eso se bloquea explícitamente. El índice único y el trigger son las redes de seguridad por si algo evita el procedimiento. Una advertencia honesta: el `FOR UPDATE` no tiene `WAIT n` (`docs/workflow-aplicacion.md`, sección 6.2), así que una transacción colgada haría esperar sin límite a los demás; una mejora sería `FOR UPDATE WAIT 5` y traducir ORA-30006 a un error de 'intenta de nuevo'."

---

## 11. Completitud de datos: qué guarda cada pantalla

Se compararon los formularios del frontend (con su `archivo:línea`) con las columnas de las tablas destino. Es un hallazgo, no se corrigió nada. En la columna "¿Se guarda?": **Sí** (llega a la columna), **Parcial** (llega pero con una salvedad), **No** (se pierde o no hay dónde).

### 11.1 De la pantalla a la base

| Pantalla | Campo de la UI | Tabla.columna | ¿Se guarda? |
|---|---|---|---|
| Registro `app/register/page.tsx` | Nombre del negocio (147-148) | dominios.nombre | Sí |
| Registro | Tipo de negocio (153-169) | dominios.tipo_negocio_id | Sí |
| Registro | Slug público (172-173) | dominios.slug | Sí |
| Registro | Correo del negocio (178-179) | dominios_correos.correo | Sí |
| Registro | Nombre (184-185) | duenos_de_dominios.nombre | Sí |
| Registro | Apellido, un solo campo (188-189) | duenos_de_dominios.apellido_1 y apellido_2 | Parcial: se parte en el primer espacio (`auth_service.py:41-48`); un apellido compuesto como "De la O" se parte mal |
| Registro | Correo del responsable (194-195) | duenos_de_dominios_correos.correo | Sí |
| Registro | Contraseña (200-201) | duenos_de_dominios.contrasena_encriptada | Sí (hash bcrypt) |
| Registro | Confirmar contraseña (210) | (ninguna) | Solo validación en el navegador |
| Registro | Teléfono (204-205) | duenos_de_dominios_telefonos.telefono | Parcial: va al dueño, no al negocio (`auth_service.py:152-161` pasa `phone=None` al negocio); `dominios_telefonos` queda vacío hasta la pantalla de configuración |
| Configuración `app/settings/business/page.tsx` | Nombre (98-99) | dominios.nombre | Sí |
| Configuración | Slug (102-103) | dominios.slug | No aplica: deshabilitado |
| Configuración | Correo (106-107) | dominios_correos.correo | Parcial: reemplaza el correo del registro en vez de agregar otro (`tenant_repository.py:_upsert_correo`) |
| Configuración | Teléfono (110-111) | dominios_telefonos.telefono | Sí |
| Configuración | Descripción (116-117) | dominios.descripcion | Sí |
| Configuración | Mensaje público (120-121) | dominios.mensaje_publico | Sí |
| Configuración | URL del logo (124-125) | dominios.logo_url | Parcial: se guarda, pero `GET /public/{slug}` devuelve `logoUrl: null` porque `get_active_by_slug` no selecciona la columna (`tenant_repository.py`); la página pública no puede mostrarlo |
| Sedes `components/admin/LocationsManager.tsx` | Nombre (222-223) | localidades.nombre | Sí |
| Sedes | Provincia, Cantón, Distrito, Código postal (227-242) | direcciones.provincia, canton, distrito, codigo_postal | Sí (fila nueva en `direcciones`, enlazada por `localidades.direccion_id`) |
| Sedes | Teléfono (247-248) | localidades_telefonos.telefono | Sí |
| Sedes | Tipo principal o secundaria (251-252) | localidades.principal | Sí |
| Categorías `CategoriesManager.tsx` | Nombre, Descripción (195-200) | categorias_servicios.nombre, descripcion | Sí |
| Categorías | Estado (204-205) | categorias_servicios.activo | Sí (solo al editar) |
| Servicios `ServicesManager.tsx` | Nombre, Categoría, Descripción (219-233) | servicios.nombre, categoria_id, descripcion | Sí |
| Servicios | Duración (237-238) | servicios.duracion_minutos | Sí |
| Servicios | Precio informativo (243-244) | servicios.precio | Parcial: si "Mostrar precio" es No, la UI manda `price: null` (línea 88) y el precio se pierde |
| Servicios | Mostrar precio (248-249) | servicios.mostrar_precio | Sí |
| Horario `AvailabilityManager.tsx` | Abierto o cerrado, hora de apertura y cierre por día (311-313; envío 155-163) | horarios.cerrado, hora_apertura, hora_cerrado (por dia_semana y localidad) | Sí |
| Horario | Sede (281-282) | horarios.localidad_id y bloques.localidad_id | Sí |
| Horario | Duración del turno, descanso, "abrir reservas para" (331-345) | (ninguna) | No: solo calculan los turnos, no se guardan como configuración |
| Horario | Cada turno generado (199-204) | bloques_de_disponibilidad.fecha_de_bloque, fecha_inicio, fecha_final | Sí |
| Reserva pública `components/booking/CustomerStep.tsx` | Nombre (103) | clientes.nombre | Sí |
| Reserva pública | Apellido, un solo campo (108) | clientes.apellido_1 y apellido_2 | Parcial: misma separación por espacio (`booking_service.py:12`) |
| Reserva pública | Correo (114) | clientes_correos.correo | Sí |
| Reserva pública | Teléfono (119) | clientes_telefonos.telefono | Sí |
| Reserva pública | Notas opcionales (124-130) | reservaciones.nota_cliente | Sí (no llega a clientes.notas) |
| Reserva pública | Servicio, sede y turno (de la URL, 65-68) | reservaciones.servicio_id, localidad_id, bloque_disponibilidad_id | Sí |
| Clientes `CustomersManager.tsx` | Nombre, Apellido, Correo, Teléfono (128-142) | clientes y tablas hijas | Sí (mismo split del apellido) |
| Clientes | (el estado del formulario trae `notes`, línea 26, pero no hay input) | clientes.notas | No: se envía vacío |
| Reservas `BookingsManager.tsx` | Confirmar, Completar, Cancelar (71) | reservaciones.estado_reservacion_id | Sí |
| Reservas | Nuevo horario al reagendar (207; envío 98-100) | reservaciones.bloque_disponibilidad_id | Sí |
| Negocios `TenantsManager.tsx` | Activar, Suspender (91) | dominios.dominio_estado_id | Sí |

### 11.2 Columnas que la base tiene y ninguna pantalla llena

| Tabla.columna | Situación |
|---|---|
| reservaciones.nota_interna | Ninguna pantalla, endpoint ni procedimiento la escribe (`sp_crear_reservacion` no tiene parámetro). La vista `v_detalle_reservaciones` la expone y los datos sembrados la traen en 7 de 100 filas. En la corrida: 0 de 4. |
| clientes.notas | `sp_crear_cliente` y `POST /customers` aceptan `notas`, pero la reserva pública no la pasa (`booking_repository.py:236-249` no envía `cliente_notas`) y el formulario de clientes no tiene el campo. En la corrida: 0 de 4. |
| clientes.apellido_2, duenos_de_dominios.apellido_2 | Sin campo propio: dependen de que la persona escriba dos apellidos en un solo campo. En la corrida funcionó (los 4 clientes lo tienen), pero la UI solo pide "Apellido". |
| registros.dueno_id, registros.superadmin_id | Los triggers los dejan en NULL. `sp_activar_dominio` y `sp_suspender_dominio` reciben `p_superadmin_id` solo para validar que exista; no lo guardan. En la corrida: 0 de 8 registros con `dueno_id`. No se sabe quién confirmó, completó o suspendió. |
| registros (por entidad) | Solo `reservaciones` tiene triggers de auditoría. Crear, activar o suspender un negocio, crear servicios o turnos no deja nada (consulta A4). |
| superadmins, superadmins_correos | Sin pantalla ni endpoint de alta: solo se siembran. |
| tipos_negocios, estados_dominios, estados_reservaciones | Catálogos sin pantalla. `POST /admin/tenants` existe en la API pero no tiene formulario. |
| 2.º correo o teléfono de cualquier entidad | Las tablas son 1:N, pero cada pantalla edita un solo valor y el PATCH reemplaza el primero. |
| duenos_de_dominios.activo y dominios.activo | Sin pantalla; el ciclo de vida usa solo `dominio_estado_id`. |
| codigos_de_rastreos.activo y expira_en | Solo los fija el trigger; no hay forma de renovar o desactivar un código. |
| direcciones (filas viejas) | Es append-only: editar la dirección de una sede inserta una fila nueva y deja la anterior sin uso (`location_repository.py:134-170`). |

### 11.3 Campos que la UI pide y se pierden

1. Precio del servicio cuando "Mostrar precio" es No (`ServicesManager.tsx:88`).
2. Teléfono del registro: se guarda, pero en el dueño y no en el negocio, aunque la pantalla no lo aclara.
3. Duración del turno, descanso y ventana de la pantalla de turnos: se usan una vez y no quedan como configuración.
4. Notas del cliente en la reserva: se guardan en la reserva, pero no en la ficha del cliente, así que no se ven en la pantalla de clientes.
5. Logo: se guarda pero no se muestra en la página pública.
6. Confirmación de contraseña: solo se valida en el navegador (correcto).

---

## 12. Hallazgos y recomendaciones

Todo lo siguiente se observó en la corrida o está citado con `archivo:línea`.

| # | Hallazgo | Evidencia | Recomendación |
|---|---|---|---|
| 1 | **Los códigos de rastreo son consecutivos y predecibles.** Se derivan de los primeros 6 bytes de `SYS_GUID()` (`FN:8-23`, `TR:9-18`), que en Oracle son casi secuenciales. Las cuatro reservas de la corrida recibieron `CITARI-Z7W7KW`, `...KX`, `...KY`, `...KZ`, y el tercero lo adiviné antes de leerlo. El código es la credencial del cliente final, así que cualquiera podría consultar o cancelar reservas ajenas probando valores vecinos. Contradice la estimación de "mil millones de combinaciones" del documento de workflow. | Corrida real | Generar el código con `DBMS_CRYPTO.RANDOMBYTES` o `DBMS_RANDOM.STRING` y limitar intentos. |
| 2 | **RESUELTO.** `public.py` llama `_require_active_tenant` en services y availability (404). Original: `GET /public/{slug}/services` y `GET /public/{slug}/availability` responden 200 con el negocio suspendido; solo la página y la reserva dan 404. | `public.py:48-66` no llama `_require_active_tenant` (línea 32) | Aplicar la misma guarda a esos dos endpoints. |
| 3 | **RESUELTO.** Nueva guarda `get_current_active_owner` en `deps.py` (alias `CurrentOwner`): 403 "Tu negocio está suspendido. Contacta al administrador."; `/auth/me` no se afecta. Original: Un dueño con token ya emitido sigue operando después de la suspensión (`GET /bookings` dio 200). | `deps.py:52-65` no consulta el estado | Revalidar `fn_dominio_activo` en la guarda o acortar el token. |
| 4 | El dashboard no cuenta todos los estados: con 4 reservas muestra 1 pendiente, 0 confirmadas, 1 cancelada; faltan `reagendada` y `completada`. | `v_dashboard_dominio` (`04-vistas.sql:79-110`), consulta I1 | Agregar columnas para reagendadas y completadas. |
| 5 | La bitácora no dice quién. `registros.dueno_id` y `superadmin_id` quedan siempre en NULL. | Consultas C4, E3, I9 | Pasar el actor al procedimiento (por ejemplo con `SYS_CONTEXT` o un parámetro) y guardarlo. |
| 6 | Solo las reservaciones se auditan. | Consulta A4 | Triggers de auditoría para dominios, servicios y bloques. |
| 7 | El registro hace dos commits; si falla el segundo queda un negocio sin dueño. | `auth_service.py:152-171`, `db.py:301` | Un único procedimiento transaccional para dominio y dueño. |
| 8 | `FOR UPDATE` sin tiempo máximo de espera. | `SP:317-321` | `FOR UPDATE WAIT 5` y mapear ORA-30006 a un mensaje claro. |
| 9 | La duración del servicio y la del turno son independientes: un servicio de 45 minutos ocupa un turno de 60 (consulta E4). | `fn_duracion_reservacion` devuelve 60 | Decidir si el turno debe seguir la duración del servicio. |
| 10 | Los 5 hallazgos de completitud de la sección 11 (`nota_interna`, `clientes.notas`, `apellido_2`, logo y teléfono del negocio). | Sección 11 | Agregar los campos a la UI o quitar las columnas. |

---

## 13. Cierre: reportes con las vistas

Para cerrar, corre la sección I del script. Muestra que todo lo que se creó queda disponible para reportes sin escribir una sola consulta compleja en la aplicación.

```sql
SELECT nombre, total_reservaciones, reservaciones_pendientes, reservaciones_confirmadas,
       reservaciones_canceladas, total_clientes, total_servicios_activos, total_localidades_activas
  FROM v_dashboard_dominio
 WHERE dominio_id = (SELECT dominio_id FROM dominios WHERE slug = '&&slug');
```

```sql
SELECT servicio_nombre, total_reservaciones, ultima_reserva
  FROM v_demanda_servicios
 WHERE dominio_id = (SELECT dominio_id FROM dominios WHERE slug = '&&slug')
 ORDER BY total_reservaciones DESC;
```

```sql
SELECT cliente_id, cliente_nombre, correo, reserva_id, servicio_nombre,
       TO_CHAR(fecha_inicio, 'YYYY-MM-DD HH24:MI') AS inicio, estado
  FROM v_historial_reservaciones_cliente
 WHERE dominio_id = (SELECT dominio_id FROM dominios WHERE slug = '&&slug')
 ORDER BY cliente_id, reserva_id;
```

```sql
SELECT bloque_id, TO_CHAR(fecha_inicio, 'YYYY-MM-DD HH24:MI') AS inicio, bloque_activo, reservado, reserva_id
  FROM v_estado_disponibilidad
 WHERE dominio_slug = '&&slug'
 ORDER BY fecha_inicio;
```

Salida real de la corrida:

```
I1: Spa Demo 29 oct 2026 | total 4 | pendientes 1 | confirmadas 0 | canceladas 1 | clientes 4 | servicios 2 | sedes 1

I2:
servicio_nombre                 | total_reservaciones | ultima_reserva
Masaje relajante 60 min         | 2                   | 2027-01-11 14:00:00
Masaje descontracturante 45 min | 2                   | 2027-01-12 09:00:00

I4:
cliente_id | cliente_nombre          | correo                     | reserva_id | servicio_nombre                 | inicio           | estado
186        | Andrea Vargas Solano    | andrea.vargas@gmail.com    | 97         | Masaje relajante 60 min         | 2027-01-11 11:00 | reagendada
187        | Diego Ramírez Cordero   | diego.ramirez@hotmail.com  | 98         | Masaje descontracturante 45 min | 2027-01-11 10:00 | completada
188        | Lucía Fernández Quesada | lucia.fernandez@gmail.com  | 99         | Masaje relajante 60 min         | 2027-01-11 14:00 | cancelada
190        | Carolina Jiménez Araya  | carolina.jimenez@gmail.com | 100        | Masaje descontracturante 45 min | 2027-01-12 09:00 | pendiente

I6:
bloque_id | inicio           | bloque_activo | reservado | reserva_id
137       | 2027-01-11 09:00 | 1             | 0         |
138       | 2027-01-11 10:00 | 0             | 1         | 98
139       | 2027-01-11 11:00 | 0             | 1         | 97
140       | 2027-01-11 14:00 | 1             | 0         |
141       | 2027-01-12 09:00 | 0             | 1         | 100
142 a 144: libres (activo 1, reservado 0)
```

Las otras consultas de la sección I cubren `v_agenda_diaria` (I3), `v_detalle_reservaciones` (I5), las funciones escalares (I7), un reporte transversal de todos los negocios (I8, solo lectura) y la completitud de datos (I9). Vuelve a correr 0.1 para mostrar la diferencia de conteos.

**Qué explicar:** "Siete vistas y seis funciones resuelven los reportes dentro de la base. La interfaz solo hace `SELECT` sobre ellas. Así el mismo reporte sirve para el dashboard, para el dueño y para el curso."

---

## 14. Anexo: datos de la corrida de ejemplo

Estos valores sirven de ejemplo y son los que trae el script. El día de la demo cambia `slug`, los códigos y los ids por los tuyos.

| Elemento | Valor |
|---|---|
| Slug | `spa-demo-20261029` |
| Negocio (dominio_id) | 65, "Spa Demo 29 oct 2026", tipo Spa (`tipo_negocio_id` 3), estado final `activo` |
| Dueño (dueno_id) | 65, Valeria Mora Jiménez, `valeria.mora.20261029@spademo-cr.com` |
| Superadmin usado | `superadmin_id` 4, `handel.enriquez@citari.admin` |
| Sede / dirección | `localidad_id` 51, `direccion_id` 51 (San José, Escazú, San Rafael, 10203) |
| Categoría | `categoria_id` 51 "Masajes" |
| Servicios | 51 "Masaje relajante 60 min" (precio visible), 52 "Masaje descontracturante 45 min" |
| Horarios | `horario_id` 72 a 78 (dias 1 a 6 y 0) |
| Turnos | `bloque_disponibilidad_id` 137 a 144 (2027-01-11 a 2027-01-13) |
| Clientes | 186 Andrea Vargas Solano, 187 Diego Ramírez Cordero, 188 Lucía Fernández Quesada, 190 Carolina Jiménez Araya (el 189 es el rechazado del paso G, revertido; el 191 el perdedor de la carrera) |
| Reserva 1 | `reserva_id` 97, `CITARI-Z7W7KW`, turno 137 reagendado al 139, estado final `reagendada` |
| Reserva 2 | `reserva_id` 98, `CITARI-Z7W7KX`, turno 138, pendiente, confirmada, completada |
| Reserva 3 | `reserva_id` 99, `CITARI-Z7W7KY`, turno 140, cancelada (turno liberado) |
| Reserva 4 (carrera) | `reserva_id` 100, `CITARI-Z7W7KZ`, turno 141, pendiente |
| Registros (bitácora) | `registro_id` 137 a 144: 4 `reserva_creada` y 4 `reserva_actualizada` |
| Bloque libre para la concurrencia | 143 |
| Intento rechazado (409) | sebastian.alfaro@gmail.com sobre el turno 138 |
| Fecha y hora de la corrida | 2026-10-29, entre las 19:44 y las 19:50 hora de Costa Rica |

Después de la demo, estos datos quedan en `CITARI_DEV`. Si hace falta limpiarlos, hay que pedírselo a quien tenga permisos de escritura; este documento y el script no borran nada.
