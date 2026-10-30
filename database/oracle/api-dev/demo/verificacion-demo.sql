-- =====================================================================
-- verificacion-demo.sql
-- Citari, demo guiada (curso SC-503 Administracion de Bases de Datos)
-- Esquema: CITARI_DEV (Oracle Autonomous Database 19c)
--
-- Como usarlo en SQL Developer:
--   1. Conectate como CITARI_DEV.
--   2. Cambia los valores de DEFINE (slug y codigos) por los del dia de la demo.
--   3. Ejecuta todo con F5 (Run Script) o bloque por bloque con Ctrl+Enter.
--      Con F5 cada consulta aparece en la pestana "Script Output".
--   4. La seccion J (concurrencia) se ejecuta en DOS ventanas y una consulta
--      de monitoreo como ADMIN. Esa seccion NO se corre completa con F5.
--
-- Todas las secciones de la A a la I son solo SELECT: no modifican datos.
-- Los datos los crea la API (la misma que usa la UI), no este script.
-- No hay contrasenas en este archivo.
-- Las horas (creado_en, actualizado_en) se guardan en UTC. Costa Rica es UTC-6.
-- =====================================================================
SET DEFINE ON
SET VERIFY OFF
SET LINESIZE 250
SET PAGESIZE 100
SET SQLBLANKLINES ON
SET SERVEROUTPUT ON

-- Valores de la corrida de ejemplo (cambialos por los de tu demo).
DEFINE slug    = 'spa-demo-20261029'
DEFINE codigo  = 'CITARI-Z7W7KW'
DEFINE codigo2 = 'CITARI-Z7W7KX'
DEFINE codigo3 = 'CITARI-Z7W7KY'
-- Bloque que ocupo la tercera reserva (se ve en F1 antes de cancelar) y correos del paso G.
DEFINE bloque3          = '140'
DEFINE correo_rechazado = 'sebastian.alfaro@gmail.com'
DEFINE correo_a         = 'carolina.jimenez@gmail.com'
DEFINE correo_b         = 'mauricio.jimenez@gmail.com'
-- Un bloque LIBRE del negocio para la seccion J (concurrencia). Elige uno con la consulta I6.
DEFINE bloque  = '143'

COLUMN nombre            FORMAT A28
COLUMN slug              FORMAT A20
COLUMN descripcion       FORMAT A40
COLUMN valor             FORMAT A40
COLUMN cliente_nombre    FORMAT A24
COLUMN servicio_nombre   FORMAT A30
COLUMN localidad_nombre  FORMAT A22
COLUMN nuevo_valor       FORMAT A60
COLUMN valor_anterior    FORMAT A12

-- =====================================================================
-- SECCION 0: Preparacion, conteos iniciales
-- =====================================================================

-- 0.1 Conteos globales de las tablas que la demo va a tocar.
-- Tomalos antes de empezar y vuelve a correrlos al final: la diferencia es lo que creo la demo.
SELECT 'dominios' AS tabla, COUNT(*) AS filas FROM dominios
UNION ALL SELECT 'duenos_de_dominios', COUNT(*) FROM duenos_de_dominios
UNION ALL SELECT 'localidades', COUNT(*) FROM localidades
UNION ALL SELECT 'servicios', COUNT(*) FROM servicios
UNION ALL SELECT 'bloques_de_disponibilidad', COUNT(*) FROM bloques_de_disponibilidad
UNION ALL SELECT 'clientes', COUNT(*) FROM clientes
UNION ALL SELECT 'reservaciones', COUNT(*) FROM reservaciones
UNION ALL SELECT 'codigos_de_rastreos', COUNT(*) FROM codigos_de_rastreos
UNION ALL SELECT 'registros', COUNT(*) FROM registros;

-- 0.2 Objetos de logica que usa la demo (deben estar VALID).
SELECT object_type, object_name, status
  FROM user_objects
 WHERE object_type IN ('PROCEDURE','FUNCTION','TRIGGER','VIEW')
   AND REGEXP_LIKE(object_name, '^(SP|FN|TR|V)_', 'i')
 ORDER BY object_type, object_name;

-- =====================================================================
-- SECCION A: Registrar el negocio y activarlo (superadmin)
-- =====================================================================

-- A1. El negocio nace 'pendiente' (sp_crear_dominio) y pasa a 'activo' (sp_activar_dominio).
-- tr_dominios_actualizado_en mueve actualizado_en en cada UPDATE. fn_dominio_activo vale 1 solo si estado = activo.
SELECT d.dominio_id, d.nombre, d.slug, ed.nombre AS estado, d.activo,
       fn_dominio_activo(d.dominio_id) AS dominio_activo,
       d.creado_en, d.actualizado_en
  FROM dominios d
  JOIN estados_dominios ed ON ed.dominio_estado_id = d.dominio_estado_id
 WHERE d.slug = '&&slug';

-- A2. Correo del negocio (sp_crear_dominio inserta en dominios_correos).
-- El telefono que pide el formulario de registro NO va aqui: va al dueno (ver A3).
SELECT 'dominios_correos' AS tabla, c.dominio_correo_id AS id, c.correo AS valor
  FROM dominios_correos c JOIN dominios d ON d.dominio_id = c.dominio_id WHERE d.slug = '&&slug'
UNION ALL
SELECT 'dominios_telefonos', t.dominio_telefono_id, t.telefono
  FROM dominios_telefonos t JOIN dominios d ON d.dominio_id = t.dominio_id WHERE d.slug = '&&slug';

-- A3. El dueno (sp_crear_dueno): el apellido se separa en apellido_1 y apellido_2, la contrasena es un hash bcrypt.
SELECT o.dueno_id, o.dominio_id, o.nombre, o.apellido_1, o.apellido_2,
       SUBSTR(o.contrasena_encriptada, 1, 7) AS hash_inicio,
       LENGTH(o.contrasena_encriptada) AS largo_hash, o.activo,
       (SELECT LISTAGG(c.correo, ',') WITHIN GROUP (ORDER BY c.dueno_correo_id) FROM duenos_de_dominios_correos c WHERE c.dueno_id = o.dueno_id) AS correos,
       (SELECT LISTAGG(t.telefono, ',') WITHIN GROUP (ORDER BY t.dueno_telefono_id) FROM duenos_de_dominios_telefonos t WHERE t.dueno_id = o.dueno_id) AS telefonos
  FROM duenos_de_dominios o JOIN dominios d ON d.dominio_id = o.dominio_id
 WHERE d.slug = '&&slug';

-- A4. Auditoria: crear y activar un negocio NO deja filas en registros (solo las reservaciones tienen triggers de auditoria).
-- Se espera 0: ni sp_crear_dominio, ni sp_crear_dueno, ni sp_activar_dominio escriben en registros.
SELECT COUNT(*) AS filas_en_registros_de_dominios
  FROM registros
 WHERE dominio_id = (SELECT dominio_id FROM dominios WHERE slug = '&&slug')
   AND nombre_entidad <> 'reservaciones';

-- A5. Multi-tenant: el slug es unico en toda la base, por eso identifica al negocio en la URL publica.
SELECT constraint_name, constraint_type, table_name
  FROM user_constraints
 WHERE constraint_name = 'UQ_DOMINIOS_SLUG';

-- =====================================================================
-- SECCION B: Configurar el negocio (dueno)
-- =====================================================================

-- B1. Perfil del negocio (PATCH /tenant/current, UPDATE directo a dominios).
-- tr_dominios_actualizado_en refresca actualizado_en. descripcion es CLOB, por eso DBMS_LOB.SUBSTR.
SELECT d.dominio_id, d.nombre, DBMS_LOB.SUBSTR(d.descripcion, 60, 1) AS descripcion,
       d.mensaje_publico, d.logo_url, d.actualizado_en
  FROM dominios d WHERE d.slug = '&&slug';

-- B2. Correo y telefono del negocio. El PATCH reemplaza el correo con que se registro (upsert sobre la fila mas antigua).
SELECT 'correo' AS tipo, c.dominio_correo_id AS id, c.correo AS valor
  FROM dominios_correos c JOIN dominios d ON d.dominio_id = c.dominio_id WHERE d.slug = '&&slug'
UNION ALL
SELECT 'telefono', t.dominio_telefono_id, t.telefono
  FROM dominios_telefonos t JOIN dominios d ON d.dominio_id = t.dominio_id WHERE d.slug = '&&slug';

-- B3. Sede: localidades + direcciones (provincia, canton, distrito, codigo postal) + localidades_telefonos.
-- La API inserta una fila nueva en direcciones y la enlaza con localidades.direccion_id.
SELECT l.localidad_id, l.nombre, l.principal, l.activo,
       a.direccion_id, a.provincia, a.canton, a.distrito, a.codigo_postal,
       (SELECT LISTAGG(t.telefono, ',') WITHIN GROUP (ORDER BY t.localidad_telefono_id)
          FROM localidades_telefonos t WHERE t.localidad_id = l.localidad_id) AS telefonos
  FROM localidades l
  JOIN direcciones a ON a.direccion_id = l.direccion_id
  JOIN dominios d ON d.dominio_id = l.dominio_id
 WHERE d.slug = '&&slug';

-- B4. Categoria y servicios (sp_crear_servicio valida que la categoria sea del mismo dominio).
-- mostrar_precio = 0 oculta el precio en la pagina publica aunque exista en la columna precio.
SELECT s.servicio_id, c.nombre AS categoria, s.nombre, DBMS_LOB.SUBSTR(s.descripcion, 40, 1) AS descripcion,
       s.duracion_minutos, s.precio, s.mostrar_precio, s.activo
  FROM servicios s
  JOIN categorias_servicios c ON c.categoria_id = s.categoria_id
  JOIN dominios d ON d.dominio_id = s.dominio_id
 WHERE d.slug = '&&slug'
 ORDER BY s.servicio_id;

-- B5. Lo que ve el publico: v_servicios_publicos oculta el precio cuando mostrar_precio = 0.
SELECT servicio_id, nombre, categoria_nombre, duracion_minutos, precio, mostrar_precio
  FROM v_servicios_publicos WHERE dominio_slug = '&&slug' ORDER BY servicio_id;

-- B6. Horario semanal (PUT /business-hours reemplaza la semana completa). dia_semana 0 = domingo ... 6 = sabado.
SELECT h.dia_semana, h.hora_apertura, h.hora_cerrado, h.cerrado
  FROM horarios h JOIN dominios d ON d.dominio_id = h.dominio_id
 WHERE d.slug = '&&slug' ORDER BY h.dia_semana;

-- B7. Turnos publicados (sp_crear_bloque_disponibilidad): todos nacen libres (activo = 1).
-- Un turno que se solapa con otro de la misma sede se rechaza con -20041 (HTTP 409).
SELECT b.bloque_disponibilidad_id AS bloque_id, b.fecha_de_bloque,
       TO_CHAR(b.fecha_inicio, 'HH24:MI') AS inicio, TO_CHAR(b.fecha_final, 'HH24:MI') AS fin,
       b.activo, fn_bloque_disponible(b.bloque_disponibilidad_id) AS disponible
  FROM bloques_de_disponibilidad b JOIN dominios d ON d.dominio_id = b.dominio_id
 WHERE d.slug = '&&slug' ORDER BY b.fecha_inicio;

-- =====================================================================
-- SECCION C: El cliente reserva (sin cuenta)
-- =====================================================================

-- C1. Cliente creado por sp_crear_cliente dentro de sp_crear_reservacion.
-- Los dos apellidos se separan en apellido_1 y apellido_2. Si el correo ya existe en el negocio, se reutiliza el cliente.
-- Observa que notas queda NULL: la nota del formulario publico va a reservaciones.nota_cliente, no a clientes.notas.
SELECT c.cliente_id, c.nombre, c.apellido_1, c.apellido_2, c.notas,
       cc.correo, ct.telefono, c.creado_en
  FROM clientes c
  JOIN dominios d ON d.dominio_id = c.dominio_id
  LEFT JOIN clientes_correos cc ON cc.cliente_id = c.cliente_id
  LEFT JOIN clientes_telefonos ct ON ct.cliente_id = c.cliente_id
 WHERE d.slug = '&&slug'
 ORDER BY c.cliente_id;

-- C2. La reservacion (sp_crear_reservacion): estado inicial 'pendiente', fechas copiadas del bloque.
-- nota_interna queda NULL: ninguna pantalla la llena.
SELECT r.reserva_id, er.nombre AS estado, r.cliente_id, r.servicio_id, r.localidad_id,
       r.bloque_disponibilidad_id AS bloque_id, r.fecha_inicio, r.fecha_final,
       r.nota_cliente, r.nota_interna, r.creado_en, r.actualizado_en
  FROM reservaciones r
  JOIN estados_reservaciones er ON er.estado_reservacion_id = r.estado_reservacion_id
  JOIN dominios d ON d.dominio_id = r.dominio_id
 WHERE d.slug = '&&slug'
 ORDER BY r.reserva_id;

-- C3. Codigo de rastreo: lo escribe el trigger tr_reservaciones_generar_rastreo (AFTER INSERT, por fila).
-- Formato CITARI- mas 6 caracteres (fn_generar_codigo_rastreo sobre SYS_GUID) y vence a los 30 dias.
SELECT cr.codigo_de_rastreo_id, cr.reserva_id, cr.codigo_rastreo, cr.expira_en, cr.activo, cr.creado_en,
       ROUND(CAST(cr.expira_en AS DATE) - CAST(cr.creado_en AS DATE)) AS dias_de_vigencia
  FROM codigos_de_rastreos cr
  JOIN reservaciones r ON r.reserva_id = cr.reserva_id
  JOIN dominios d ON d.dominio_id = r.dominio_id
 WHERE d.slug = '&&slug'
 ORDER BY cr.reserva_id;

-- C4. Auditoria: tr_reservaciones_auditar_insert escribe 'reserva_creada' en registros (dueno_id y superadmin_id quedan NULL).
SELECT g.registro_id, g.accion, g.nombre_entidad, g.entidad_id, g.dueno_id, g.superadmin_id,
       g.valor_anterior, g.nuevo_valor, g.creado_en
  FROM registros g JOIN dominios d ON d.dominio_id = g.dominio_id
 WHERE d.slug = '&&slug'
 ORDER BY g.registro_id;

-- C5. El turno quedo ocupado: sp_crear_reservacion hace UPDATE ... activo = 0 y mueve actualizado_en del bloque.
-- v_estado_disponibilidad calcula 'reservado' contra reservaciones no canceladas. fn_bloque_disponible devuelve 0.
SELECT e.bloque_id, TO_CHAR(e.fecha_inicio, 'YYYY-MM-DD HH24:MI') AS inicio, e.bloque_activo, e.reservado, e.reserva_id,
       fn_bloque_disponible(e.bloque_id) AS disponible, b.creado_en, b.actualizado_en
  FROM v_estado_disponibilidad e
  JOIN bloques_de_disponibilidad b ON b.bloque_disponibilidad_id = e.bloque_id
 WHERE e.dominio_slug = '&&slug'
 ORDER BY e.fecha_inicio;

-- C6. Lo que consulta el cliente por su codigo: v_detalle_reservaciones.
-- fn_duracion_reservacion calcula los minutos reales del turno (60), no la duracion del servicio.
SELECT v.reserva_id, v.codigo_rastreo, v.cliente_nombre, v.cliente_correo, v.servicio_nombre,
       v.duracion_minutos AS min_servicio, fn_duracion_reservacion(v.reserva_id) AS min_turno,
       v.localidad_nombre, v.estado, v.fecha_inicio, v.nota_cliente
  FROM v_detalle_reservaciones v
 WHERE v.dominio_slug = '&&slug'
 ORDER BY v.reserva_id;

-- C7. Funciones y vista de resumen del negocio.
SELECT d.dominio_id, fn_total_reservaciones_por_dominio(d.dominio_id) AS total_reservas_dominio,
       fn_total_reservaciones_por_servicio(51) AS reservas_servicio_51
  FROM dominios d WHERE d.slug = '&&slug';

-- C8. Resumen del negocio en la vista del dashboard.
SELECT * FROM v_dashboard_dominio WHERE dominio_id = (SELECT dominio_id FROM dominios WHERE slug = '&&slug');

-- =====================================================================
-- SECCION D: Consultar por codigo y reagendar
-- =====================================================================

-- D1. Consulta por codigo (GET /track/{codigo}): la API hace este SELECT sobre v_detalle_reservaciones.
SELECT v.reserva_id, v.codigo_rastreo, v.cliente_nombre, v.servicio_nombre, v.estado,
       v.fecha_inicio, v.fecha_final, v.localidad_nombre
  FROM v_detalle_reservaciones v
 WHERE v.codigo_rastreo = '&&codigo';

-- D2. Despues de reagendar (POST /track/{codigo}/reschedule -> sp_reagendar_reservacion):
-- la misma reserva y el mismo codigo, con estado 'reagendada', otro bloque, nuevas fechas y actualizado_en movido.
SELECT r.reserva_id, er.nombre AS estado, r.bloque_disponibilidad_id AS bloque_id,
       r.fecha_inicio, r.fecha_final, r.creado_en, r.actualizado_en, cr.codigo_rastreo
  FROM reservaciones r
  JOIN estados_reservaciones er ON er.estado_reservacion_id = r.estado_reservacion_id
  JOIN codigos_de_rastreos cr ON cr.reserva_id = r.reserva_id
 WHERE cr.codigo_rastreo = '&&codigo';

-- D3. Los bloques del negocio (primeros 6): el viejo y el nuevo de la reserva reagendada.
-- El bloque nuevo queda activo = 0 (lo marca sp_reagendar_reservacion con FOR UPDATE).
-- El bloque anterior vuelve a activo = 1 por tr_liberar_bloque_al_cancelar (rama de cambio de bloque).
SELECT e.bloque_id, TO_CHAR(e.fecha_inicio, 'YYYY-MM-DD HH24:MI') AS inicio, e.bloque_activo, e.reservado, e.reserva_id,
       fn_bloque_disponible(e.bloque_id) AS disponible, b.actualizado_en
  FROM v_estado_disponibilidad e
  JOIN bloques_de_disponibilidad b ON b.bloque_disponibilidad_id = e.bloque_id
 WHERE e.dominio_slug = '&&slug'
 ORDER BY e.fecha_inicio
 FETCH FIRST 6 ROWS ONLY;

-- D4. Auditoria del cambio de estado: tr_reservaciones_auditar_update (solo cuando cambia el estado).
SELECT g.registro_id, g.accion, g.entidad_id AS reserva_id, g.valor_anterior, g.nuevo_valor, g.creado_en
  FROM registros g
  JOIN codigos_de_rastreos cr ON cr.reserva_id = g.entidad_id
 WHERE g.nombre_entidad = 'reservaciones' AND cr.codigo_rastreo = '&&codigo'
 ORDER BY g.registro_id;

-- D5. Integridad: el indice unico ux_reservaciones_bloque garantiza una sola reserva viva por bloque.
-- Esta consulta busca bloques con mas de una reserva no cancelada. Debe devolver 0 filas.
SELECT r.bloque_disponibilidad_id AS bloque_id, COUNT(*) AS reservas_vivas
  FROM reservaciones r
  JOIN estados_reservaciones er ON er.estado_reservacion_id = r.estado_reservacion_id
  JOIN dominios d ON d.dominio_id = r.dominio_id
 WHERE d.slug = '&&slug' AND er.nombre <> 'cancelada' AND r.bloque_disponibilidad_id IS NOT NULL
 GROUP BY r.bloque_disponibilidad_id
HAVING COUNT(*) > 1;

-- =====================================================================
-- SECCION E: Segunda reserva, el dueno la confirma y la completa
-- =====================================================================

-- E1. Segundo cliente (otro correo, otro cliente_id). El telefono con prefijo +506 se guarda tal cual.
SELECT c.cliente_id, c.nombre, c.apellido_1, c.apellido_2, cc.correo, ct.telefono
  FROM clientes c
  JOIN dominios d ON d.dominio_id = c.dominio_id
  JOIN clientes_correos cc ON cc.cliente_id = c.cliente_id
  JOIN clientes_telefonos ct ON ct.cliente_id = c.cliente_id
 WHERE d.slug = '&&slug'
 ORDER BY c.cliente_id;

-- E2. Estado de la reserva 2 tras cada accion del dueno:
-- sp_confirmar_reservacion (pendiente a confirmada) y despues sp_completar_reservacion (confirmada a completada).
-- Cada UPDATE mueve actualizado_en y dispara tr_reservaciones_auditar_update.
SELECT r.reserva_id, er.nombre AS estado, r.bloque_disponibilidad_id AS bloque_id,
       r.creado_en, r.actualizado_en, cr.codigo_rastreo
  FROM reservaciones r
  JOIN estados_reservaciones er ON er.estado_reservacion_id = r.estado_reservacion_id
  JOIN codigos_de_rastreos cr ON cr.reserva_id = r.reserva_id
 WHERE cr.codigo_rastreo = '&&codigo2';

-- E3. Bitacora completa de la reserva 2: una fila por cada cambio de estado, con estado anterior y nuevo.
-- dueno_id sigue en NULL: el trigger no sabe quien hizo el cambio.
SELECT g.registro_id, g.accion, g.valor_anterior, g.nuevo_valor, g.dueno_id, g.creado_en
  FROM registros g
  JOIN codigos_de_rastreos cr ON cr.reserva_id = g.entidad_id
 WHERE g.nombre_entidad = 'reservaciones' AND cr.codigo_rastreo = '&&codigo2'
 ORDER BY g.registro_id;

-- E4. Una reserva completada conserva su bloque (el trigger de liberacion solo actua al cancelar o reagendar).
-- La duracion del servicio (45) y la del turno (60) son datos distintos: fn_duracion_reservacion mide el turno.
SELECT v.reserva_id, v.estado, v.servicio_nombre, v.duracion_minutos AS min_servicio,
       fn_duracion_reservacion(v.reserva_id) AS min_turno, v.fecha_inicio, v.fecha_final
  FROM v_detalle_reservaciones v
 WHERE v.codigo_rastreo = '&&codigo2';

-- E5. Agenda del dia (v_agenda_diaria): lo que ve el dueno por dia, con el estado de cada cita.
SELECT TO_CHAR(a.fecha, 'YYYY-MM-DD') AS fecha, TO_CHAR(a.fecha_inicio, 'HH24:MI') AS inicio,
       a.servicio_nombre, a.cliente_nombre, a.localidad_nombre, a.estado
  FROM v_agenda_diaria a
 WHERE a.dominio_id = (SELECT dominio_id FROM dominios WHERE slug = '&&slug')
 ORDER BY a.fecha_inicio;

-- =====================================================================
-- SECCION F: Tercera reserva, la cancela el cliente
-- =====================================================================

-- F1. Estado de la reserva 3 y de su bloque. Se corre dos veces: antes y despues de cancelar.
-- Antes: estado pendiente, bloque 140 con activo = 0. Despues de POST /track/{codigo}/cancel (sp_cancelar_reservacion):
-- estado cancelada, y tr_liberar_bloque_al_cancelar (BEFORE UPDATE) pone bloque_disponibilidad_id = NULL en la reserva
-- y devuelve el bloque a activo = 1.
SELECT r.reserva_id, er.nombre AS estado, r.bloque_disponibilidad_id AS bloque_en_reserva,
       r.fecha_inicio, r.actualizado_en
  FROM reservaciones r
  JOIN estados_reservaciones er ON er.estado_reservacion_id = r.estado_reservacion_id
  JOIN codigos_de_rastreos cr ON cr.reserva_id = r.reserva_id
 WHERE cr.codigo_rastreo = '&&codigo3';

-- F2. El bloque que ocupaba la reserva 3 (DEFINE bloque3): vuelve a activo = 1 y a disponible.
SELECT b.bloque_disponibilidad_id AS bloque_id, TO_CHAR(b.fecha_inicio, 'YYYY-MM-DD HH24:MI') AS inicio,
       b.activo, fn_bloque_disponible(b.bloque_disponibilidad_id) AS disponible, b.actualizado_en
  FROM bloques_de_disponibilidad b JOIN dominios d ON d.dominio_id = b.dominio_id
 WHERE d.slug = '&&slug' AND b.bloque_disponibilidad_id = &&bloque3;

-- F3. Auditoria: reserva_creada y reserva_actualizada (pendiente a cancelada) de la reserva 3.
SELECT g.registro_id, g.accion, g.valor_anterior, g.nuevo_valor, g.creado_en
  FROM registros g
  JOIN codigos_de_rastreos cr ON cr.reserva_id = g.entidad_id
 WHERE g.nombre_entidad = 'reservaciones' AND cr.codigo_rastreo = '&&codigo3'
 ORDER BY g.registro_id;

-- F4. La reserva cancelada conserva su historial (fecha, cliente, codigo) aunque ya no tenga bloque.
SELECT v.reserva_id, v.codigo_rastreo, v.cliente_nombre, v.servicio_nombre, v.estado, v.fecha_inicio
  FROM v_detalle_reservaciones v
 WHERE v.codigo_rastreo = '&&codigo3';

-- F5. Disponibilidad y dashboard despues de las tres reservas: la cancelada libero su turno.
SELECT e.bloque_id, TO_CHAR(e.fecha_inicio, 'YYYY-MM-DD HH24:MI') AS inicio, e.bloque_activo, e.reservado, e.reserva_id
  FROM v_estado_disponibilidad e
 WHERE e.dominio_slug = '&&slug'
 ORDER BY e.fecha_inicio;

-- F6. Conteos por estado en el dashboard del negocio.
SELECT total_reservaciones, reservaciones_pendientes, reservaciones_confirmadas, reservaciones_canceladas,
       total_clientes, total_servicios_activos, total_localidades_activas
  FROM v_dashboard_dominio WHERE dominio_id = (SELECT dominio_id FROM dominios WHERE slug = '&&slug');

-- =====================================================================
-- SECCION G: Intento de doble reserva del mismo turno (HTTP 409)
-- =====================================================================
-- Contexto: otro cliente (DEFINE correo_rechazado) pide el turno que ya tiene la reserva 2 (codigo2).
-- La API responde 409 "El bloque de disponibilidad ya esta ocupado." (ORA-20040).

-- G1. Solo hay UNA reserva en ese turno: la del primer cliente (codigo2).
SELECT r.reserva_id, er.nombre AS estado, r.bloque_disponibilidad_id AS bloque_id, cr.codigo_rastreo
  FROM reservaciones r
  JOIN estados_reservaciones er ON er.estado_reservacion_id = r.estado_reservacion_id
  JOIN codigos_de_rastreos cr ON cr.reserva_id = r.reserva_id
  JOIN dominios d ON d.dominio_id = r.dominio_id
 WHERE d.slug = '&&slug'
   AND r.bloque_disponibilidad_id = (SELECT x.bloque_disponibilidad_id FROM reservaciones x
                                      JOIN codigos_de_rastreos k ON k.reserva_id = x.reserva_id
                                     WHERE k.codigo_rastreo = '&&codigo2');

-- G2. Atomicidad: el procedimiento creo al cliente rechazado antes de descubrir el conflicto,
-- pero la API hizo ROLLBACK. Se espera 0 filas: no quedo cliente, ni reserva, ni codigo, ni registro.
SELECT cc.cliente_id, cc.correo
  FROM clientes_correos cc
 WHERE cc.correo = '&&correo_rechazado';

-- G3. Las defensas fisicas contra la doble reserva: indice unico sobre el bloque y los triggers de reservaciones.
SELECT 'INDICE' AS tipo, index_name AS nombre, uniqueness AS detalle
  FROM user_indexes WHERE index_name = 'UX_RESERVACIONES_BLOQUE'
UNION ALL
SELECT 'TRIGGER', trigger_name, trigger_type || ' ' || triggering_event
  FROM user_triggers WHERE table_name = 'RESERVACIONES'
 ORDER BY 1, 2;

-- G4. Extra, carrera simultanea: dos peticiones al mismo tiempo sobre el mismo turno libre (correo_a y correo_b).
-- Una gano (201) y la otra recibio 409. Solo existe el cliente ganador y una sola reserva en el bloque.
SELECT cc.correo, r.reserva_id, r.bloque_disponibilidad_id AS bloque_id
  FROM clientes_correos cc
  LEFT JOIN reservaciones r ON r.cliente_id = cc.cliente_id
 WHERE cc.correo IN ('&&correo_a', '&&correo_b');

-- =====================================================================
-- SECCION H: El superadmin suspende el negocio y lo reactiva
-- =====================================================================

-- H1. Estado del negocio. Se corre tres veces: activo, suspendido (despues de POST /admin/tenants/{id}/suspend) y reactivado.
-- sp_suspender_dominio / sp_activar_dominio cambian dominio_estado_id y tr_dominios_actualizado_en mueve actualizado_en.
-- fn_dominio_activo pasa a 0 mientras esta suspendido, y de eso depende que la pagina publica responda 404.
SELECT d.dominio_id, d.slug, ed.nombre AS estado, d.activo,
       fn_dominio_activo(d.dominio_id) AS dominio_activo, d.actualizado_en
  FROM dominios d JOIN estados_dominios ed ON ed.dominio_estado_id = d.dominio_estado_id
 WHERE d.slug = '&&slug';

-- H2. La consulta que usa GET /public/{slug}: solo devuelve fila si fn_dominio_activo = 1.
-- Suspendido: 0 filas (la API responde 404). Activo: 1 fila.
SELECT d.dominio_id, d.slug, d.nombre
  FROM dominios d
 WHERE d.slug = '&&slug' AND fn_dominio_activo(d.dominio_id) = 1;

-- H3. Los datos del negocio NO se borran ni se tocan al suspender: las reservaciones siguen intactas.
SELECT d.slug, fn_total_reservaciones_por_dominio(d.dominio_id) AS total_reservaciones,
       (SELECT COUNT(*) FROM bloques_de_disponibilidad b WHERE b.dominio_id = d.dominio_id) AS bloques
  FROM dominios d WHERE d.slug = '&&slug';

-- H4. Otros negocios no se afectan: estados de dominios (multi-tenant).
SELECT ed.nombre AS estado, COUNT(*) AS negocios
  FROM dominios d JOIN estados_dominios ed ON ed.dominio_estado_id = d.dominio_estado_id
 GROUP BY ed.nombre ORDER BY ed.nombre;

-- =====================================================================
-- SECCION I: Cierre, reportes con las vistas
-- =====================================================================

-- I1. v_dashboard_dominio: resumen por negocio (lo que muestra /dashboard).
SELECT nombre, total_reservaciones, reservaciones_pendientes, reservaciones_confirmadas,
       reservaciones_canceladas, total_clientes, total_servicios_activos, total_localidades_activas
  FROM v_dashboard_dominio
 WHERE dominio_id = (SELECT dominio_id FROM dominios WHERE slug = '&&slug');

-- I2. v_demanda_servicios: cuantas reservas tiene cada servicio y la fecha de la ultima.
SELECT servicio_nombre, total_reservaciones, ultima_reserva
  FROM v_demanda_servicios
 WHERE dominio_id = (SELECT dominio_id FROM dominios WHERE slug = '&&slug')
 ORDER BY total_reservaciones DESC;

-- I3. v_agenda_diaria: la agenda del negocio ordenada por fecha.
SELECT TO_CHAR(fecha_inicio, 'YYYY-MM-DD HH24:MI') AS inicio, servicio_nombre, cliente_nombre, estado
  FROM v_agenda_diaria
 WHERE dominio_id = (SELECT dominio_id FROM dominios WHERE slug = '&&slug')
 ORDER BY fecha_inicio;

-- I4. v_historial_reservaciones_cliente: todas las reservas por cliente con su correo.
SELECT cliente_id, cliente_nombre, correo, reserva_id, servicio_nombre,
       TO_CHAR(fecha_inicio, 'YYYY-MM-DD HH24:MI') AS inicio, estado
  FROM v_historial_reservaciones_cliente
 WHERE dominio_id = (SELECT dominio_id FROM dominios WHERE slug = '&&slug')
 ORDER BY cliente_id, reserva_id;

-- I5. v_detalle_reservaciones: una fila por reserva con cliente, servicio, sede, estado y codigo.
SELECT reserva_id, codigo_rastreo, cliente_nombre, servicio_nombre, estado,
       TO_CHAR(fecha_inicio, 'YYYY-MM-DD HH24:MI') AS inicio
  FROM v_detalle_reservaciones
 WHERE dominio_slug = '&&slug'
 ORDER BY reserva_id;

-- I6. v_estado_disponibilidad: que turnos estan libres y cuales ocupados.
SELECT bloque_id, TO_CHAR(fecha_inicio, 'YYYY-MM-DD HH24:MI') AS inicio, bloque_activo, reservado, reserva_id
  FROM v_estado_disponibilidad
 WHERE dominio_slug = '&&slug'
 ORDER BY fecha_inicio;

-- I7. Funciones escalares sobre el negocio y un bloque.
SELECT fn_dominio_activo(d.dominio_id) AS dominio_activo,
       fn_total_reservaciones_por_dominio(d.dominio_id) AS total_reservaciones,
       (SELECT MIN(b.bloque_disponibilidad_id) FROM bloques_de_disponibilidad b
         WHERE b.dominio_id = d.dominio_id AND fn_bloque_disponible(b.bloque_disponibilidad_id) = 1) AS primer_bloque_libre
  FROM dominios d WHERE d.slug = '&&slug';

-- I8. Reporte transversal de todos los negocios (solo lectura): los 5 con mas reservaciones.
SELECT * FROM (
  SELECT nombre, total_reservaciones, reservaciones_canceladas, total_clientes
    FROM v_dashboard_dominio ORDER BY total_reservaciones DESC, nombre
) WHERE ROWNUM <= 5;

-- I9. Completitud de datos de este negocio: cuantas filas tienen valor en columnas que ninguna pantalla llena.
-- Con la demo completa se espera: nota_interna 0, clientes.notas 0, registros.dueno_id 0 y registros.superadmin_id 0.
SELECT 'reservaciones.nota_interna' AS columna, COUNT(*) AS filas, COUNT(r.nota_interna) AS con_valor
  FROM reservaciones r JOIN dominios d ON d.dominio_id = r.dominio_id WHERE d.slug = '&&slug'
UNION ALL
SELECT 'reservaciones.nota_cliente', COUNT(*), COUNT(r.nota_cliente)
  FROM reservaciones r JOIN dominios d ON d.dominio_id = r.dominio_id WHERE d.slug = '&&slug'
UNION ALL
SELECT 'clientes.notas', COUNT(*), COUNT(c.notas)
  FROM clientes c JOIN dominios d ON d.dominio_id = c.dominio_id WHERE d.slug = '&&slug'
UNION ALL
SELECT 'clientes.apellido_2', COUNT(*), COUNT(c.apellido_2)
  FROM clientes c JOIN dominios d ON d.dominio_id = c.dominio_id WHERE d.slug = '&&slug'
UNION ALL
SELECT 'registros.dueno_id', COUNT(*), COUNT(g.dueno_id)
  FROM registros g JOIN dominios d ON d.dominio_id = g.dominio_id WHERE d.slug = '&&slug'
UNION ALL
SELECT 'registros.superadmin_id', COUNT(*), COUNT(g.superadmin_id)
  FROM registros g JOIN dominios d ON d.dominio_id = g.dominio_id WHERE d.slug = '&&slug';

-- =====================================================================
-- SECCION J: Concurrencia en vivo, dos ventanas y un monitor
-- =====================================================================
-- ATENCION: esta seccion NO se corre completa con F5. Cada bloque va en su propia ventana:
--   Ventana 1: hoja de trabajo conectada como CITARI_DEV.
--   Ventana 2: OTRA hoja con su propia sesion (en SQL Developer: Ctrl+Shift+N, "hoja de trabajo sin compartir").
--   Ventana 3: conexion ADMIN para el monitoreo.
-- Si por error corres todo en una sola sesion no pasa nada grave: la ventana 2 termina con ROLLBACK y no deja datos.
-- Antes de empezar, elige un bloque LIBRE (consulta I7 o I6) y ponlo en DEFINE bloque.

-- ---------------------------------------------------------------------
-- J1. VENTANA 1 (CITARI_DEV): toma el lock de fila del bloque y NO hace COMMIT.
-- Es lo mismo que hace sp_crear_reservacion al abrir su cursor FOR UPDATE (05-procedimientos.sql, cursor c_bloque).
-- Deja esta ventana abierta. La transaccion sigue viva hasta que escribas COMMIT o ROLLBACK (paso J5).
-- ---------------------------------------------------------------------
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

-- J2. VENTANA 1 (opcional): una lectura normal NO se bloquea (Oracle usa versiones, MVCC).
-- Esto demuestra que el lock solo frena a quien quiere escribir o hacer FOR UPDATE sobre la misma fila.
SELECT bloque_disponibilidad_id, activo FROM bloques_de_disponibilidad WHERE bloque_disponibilidad_id = &&bloque;

-- ---------------------------------------------------------------------
-- J3. VENTANA 2 (otra sesion de CITARI_DEV): intenta reservar el MISMO bloque.
-- sp_crear_reservacion llega a OPEN c_bloque (FOR UPDATE) y se queda ESPERANDO: la hoja muestra "Ejecutando..." sin terminar.
-- Cuando la ventana 1 haga ROLLBACK (o COMMIT), esta sesion continua. Termina con ROLLBACK para no dejar datos de prueba.
-- ---------------------------------------------------------------------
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

-- ---------------------------------------------------------------------
-- J4. VENTANA 3 (conexion ADMIN): monitoreo mientras la ventana 2 esta esperando.
-- NO se pueden ejecutar con CITARI_DEV: requieren privilegios sobre las vistas V$ y DBA_.
-- (Estas consultas se escribieron pero no se ejecutaron en la preparacion de esta demo.)
-- ---------------------------------------------------------------------

-- J4.1 Quien espera y quien bloquea. La sesion en espera muestra blocking_session = sid de la ventana 1
-- y event = 'enq: TX - row lock contention'.
SELECT s.sid, s.serial# AS serial, s.username, s.status, s.event, s.seconds_in_wait,
       s.blocking_session, s.sql_id
  FROM v$session s
 WHERE s.username = 'CITARI_DEV'
   AND (s.blocking_session IS NOT NULL
        OR s.sid IN (SELECT blocking_session FROM v$session WHERE blocking_session IS NOT NULL))
 ORDER BY s.blocking_session NULLS FIRST;

-- J4.2 Los locks. En la ventana 1: type TX, lmode 6 (exclusivo), block = 1.
-- En la ventana 2: type TX, lmode 0, request 6 (pidiendo el mismo lock). Tambien aparece un TM (lock de tabla) con lmode 3.
SELECT l.sid, s.username, l.type, l.lmode, l.request, l.block, l.ctime AS segundos, o.object_name
  FROM v$lock l
  JOIN v$session s ON s.sid = l.sid
  LEFT JOIN dba_objects o ON o.object_id = l.id1 AND l.type = 'TM'
 WHERE s.username = 'CITARI_DEV' AND l.type IN ('TX', 'TM')
 ORDER BY l.block DESC, l.sid;

-- J4.3 Que sentencia esta esperando (debe ser el EXECUTE de la ventana 2 o el SELECT ... FOR UPDATE del procedimiento).
SELECT w.sid, w.blocking_session, SUBSTR(q.sql_text, 1, 120) AS sql_text
  FROM v$session w
  JOIN v$sql q ON q.sql_id = w.sql_id AND q.child_number = w.sql_child_number
 WHERE w.blocking_session IS NOT NULL AND w.username = 'CITARI_DEV';

-- J4.4 Vistas clasicas de bloqueo (existen solo si el administrador ejecuto catblock.sql).
SELECT waiting_session, holding_session, lock_type, mode_held, mode_requested FROM dba_waiters;
SELECT holding_session FROM dba_blockers;

-- ---------------------------------------------------------------------
-- J5. VENTANA 1 (CITARI_DEV): libera el lock. Elige UNA de las dos opciones.
-- ---------------------------------------------------------------------
-- Opcion A: ROLLBACK. El bloque queda como estaba (activo = 1), la ventana 2 se desbloquea y logra reservar
-- (y luego hace su propio ROLLBACK).
ROLLBACK;

-- Opcion B (variante "carrera real", escribe datos): en lugar de J1 usa, en la ventana 1,
--   sp_crear_reservacion(... el mismo bloque, otro cliente ..., p_reserva_id => v_reserva);   -- SIN commit
-- y despues de ver a la ventana 2 esperando haz COMMIT. La ventana 2 se desbloquea, relee activo = 0 y falla con
--   ORA-20040: El bloque de disponibilidad ya esta ocupado.    (la API lo traduce a HTTP 409)
-- Esta variante deja una reserva real: cancelala despues con POST /track/{codigo}/cancel.
-- COMMIT;

-- J6. Despues de liberar, verifica que no quedo nada raro: el bloque y sus reservas vivas.
SELECT b.bloque_disponibilidad_id AS bloque_id, b.activo, fn_bloque_disponible(b.bloque_disponibilidad_id) AS disponible,
       (SELECT COUNT(*) FROM reservaciones r WHERE r.bloque_disponibilidad_id = b.bloque_disponibilidad_id) AS reservas_en_bloque,
       (SELECT COUNT(*) FROM clientes_correos WHERE correo = 'concurrencia.demo@example.com') AS clientes_de_prueba
  FROM bloques_de_disponibilidad b
 WHERE b.bloque_disponibilidad_id = &&bloque;
