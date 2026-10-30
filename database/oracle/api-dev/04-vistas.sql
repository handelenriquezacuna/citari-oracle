-- 04-vistas.sql (Oracle)
-- Proyecto: Citari. 7 vistas; port de sqlserver-legacy/06-views.sql.
-- Re-ejecutable (CREATE OR REPLACE). Alias en minuscula sin comillas.

-- 1. v_detalle_reservaciones
CREATE OR REPLACE VIEW v_detalle_reservaciones AS
SELECT
    r.reserva_id,
    r.dominio_id,
    d.nombre                                  AS dominio_nombre,
    d.slug                                    AS dominio_slug,
    c.cliente_id,
    TRIM(c.nombre || ' ' || c.apellido_1 || NVL2(c.apellido_2, ' ' || c.apellido_2, '')) AS cliente_nombre,
    cco.correo                                AS cliente_correo,
    s.servicio_id,
    s.nombre                                  AS servicio_nombre,
    s.duracion_minutos,
    l.localidad_id,
    l.nombre                                  AS localidad_nombre,
    er.nombre                                 AS estado,
    r.fecha_inicio,
    r.fecha_final,
    r.nota_cliente,
    r.nota_interna,
    cr.codigo_rastreo,
    r.creado_en
FROM reservaciones r
JOIN dominios d ON d.dominio_id = r.dominio_id
JOIN clientes c ON c.cliente_id = r.cliente_id
JOIN servicios s ON s.servicio_id = r.servicio_id
JOIN localidades l ON l.localidad_id = r.localidad_id
JOIN estados_reservaciones er ON er.estado_reservacion_id = r.estado_reservacion_id
LEFT JOIN codigos_de_rastreos cr ON cr.reserva_id = r.reserva_id
OUTER APPLY (
    SELECT cc.correo
    FROM clientes_correos cc
    WHERE cc.cliente_id = c.cliente_id
    ORDER BY cc.cliente_correo_id
    FETCH FIRST 1 ROWS ONLY
) cco;

-- 2. v_agenda_diaria
CREATE OR REPLACE VIEW v_agenda_diaria AS
SELECT
    r.dominio_id,
    TRUNC(r.fecha_inicio)                     AS fecha,
    r.fecha_inicio,
    r.fecha_final,
    s.nombre                                  AS servicio_nombre,
    TRIM(c.nombre || ' ' || c.apellido_1 || NVL2(c.apellido_2, ' ' || c.apellido_2, '')) AS cliente_nombre,
    l.nombre                                  AS localidad_nombre,
    er.nombre                                 AS estado
FROM reservaciones r
JOIN clientes c ON c.cliente_id = r.cliente_id
JOIN servicios s ON s.servicio_id = r.servicio_id
JOIN localidades l ON l.localidad_id = r.localidad_id
JOIN estados_reservaciones er ON er.estado_reservacion_id = r.estado_reservacion_id;

-- 3. v_servicios_publicos
CREATE OR REPLACE VIEW v_servicios_publicos AS
SELECT
    s.servicio_id,
    s.dominio_id,
    d.slug                                    AS dominio_slug,
    cat.nombre                                AS categoria_nombre,
    s.nombre,
    s.descripcion,
    s.duracion_minutos,
    CASE WHEN s.mostrar_precio = 1 THEN s.precio ELSE NULL END AS precio,
    s.mostrar_precio
FROM servicios s
JOIN categorias_servicios cat ON cat.categoria_id = s.categoria_id
JOIN dominios d ON d.dominio_id = s.dominio_id
WHERE s.activo = 1
  AND cat.activo = 1
  AND d.activo = 1;

-- 4. v_dashboard_dominio
CREATE OR REPLACE VIEW v_dashboard_dominio AS
SELECT
    d.dominio_id,
    d.nombre,
    NVL(rb.total_reservaciones, 0)       AS total_reservaciones,
    NVL(rb.reservaciones_pendientes, 0)  AS reservaciones_pendientes,
    NVL(rb.reservaciones_confirmadas, 0) AS reservaciones_confirmadas,
    NVL(rb.reservaciones_canceladas, 0)  AS reservaciones_canceladas,
    NVL(rb.reservaciones_reagendadas, 0) AS reservaciones_reagendadas,
    NVL(rb.reservaciones_completadas, 0) AS reservaciones_completadas,
    NVL(cl.total_clientes, 0)            AS total_clientes,
    NVL(sv.total_servicios_activos, 0)   AS total_servicios_activos,
    NVL(lo.total_localidades_activas, 0) AS total_localidades_activas
FROM dominios d
LEFT JOIN (
    SELECT
        r.dominio_id,
        COUNT(*)                                                   AS total_reservaciones,
        SUM(CASE WHEN er.nombre = 'pendiente'  THEN 1 ELSE 0 END)  AS reservaciones_pendientes,
        SUM(CASE WHEN er.nombre = 'confirmada' THEN 1 ELSE 0 END)  AS reservaciones_confirmadas,
        SUM(CASE WHEN er.nombre = 'cancelada'  THEN 1 ELSE 0 END)  AS reservaciones_canceladas,
        SUM(CASE WHEN er.nombre = 'reagendada' THEN 1 ELSE 0 END)  AS reservaciones_reagendadas,
        SUM(CASE WHEN er.nombre = 'completada' THEN 1 ELSE 0 END)  AS reservaciones_completadas
    FROM reservaciones r
    JOIN estados_reservaciones er ON er.estado_reservacion_id = r.estado_reservacion_id
    GROUP BY r.dominio_id
) rb ON rb.dominio_id = d.dominio_id
LEFT JOIN (
    SELECT dominio_id, COUNT(*) AS total_clientes FROM clientes GROUP BY dominio_id
) cl ON cl.dominio_id = d.dominio_id
LEFT JOIN (
    SELECT dominio_id, COUNT(*) AS total_servicios_activos FROM servicios WHERE activo = 1 GROUP BY dominio_id
) sv ON sv.dominio_id = d.dominio_id
LEFT JOIN (
    SELECT dominio_id, COUNT(*) AS total_localidades_activas FROM localidades WHERE activo = 1 GROUP BY dominio_id
) lo ON lo.dominio_id = d.dominio_id;

-- 5. v_estado_disponibilidad
CREATE OR REPLACE VIEW v_estado_disponibilidad AS
SELECT
    b.bloque_disponibilidad_id AS bloque_id,
    b.dominio_id,
    d.slug                     AS dominio_slug,
    b.localidad_id,
    l.nombre                   AS localidad_nombre,
    b.fecha_de_bloque,
    b.fecha_inicio,
    b.fecha_final,
    b.activo                   AS bloque_activo,
    CASE WHEN r.reserva_id IS NOT NULL THEN 1 ELSE 0 END AS reservado,
    r.reserva_id
FROM bloques_de_disponibilidad b
JOIN localidades l ON l.localidad_id = b.localidad_id
JOIN dominios d ON d.dominio_id = b.dominio_id
LEFT JOIN (
    SELECT r0.reserva_id, r0.bloque_disponibilidad_id
    FROM reservaciones r0
    JOIN estados_reservaciones er2 ON er2.estado_reservacion_id = r0.estado_reservacion_id
    WHERE er2.nombre <> 'cancelada'
) r ON r.bloque_disponibilidad_id = b.bloque_disponibilidad_id;

-- 6. v_historial_reservaciones_cliente
CREATE OR REPLACE VIEW v_historial_reservaciones_cliente AS
SELECT
    c.cliente_id,
    c.dominio_id,
    TRIM(c.nombre || ' ' || c.apellido_1 || NVL2(c.apellido_2, ' ' || c.apellido_2, '')) AS cliente_nombre,
    cco.correo,
    r.reserva_id,
    s.nombre AS servicio_nombre,
    r.fecha_inicio,
    er.nombre AS estado,
    r.creado_en
FROM clientes c
JOIN reservaciones r ON r.cliente_id = c.cliente_id
JOIN servicios s ON s.servicio_id = r.servicio_id
JOIN estados_reservaciones er ON er.estado_reservacion_id = r.estado_reservacion_id
OUTER APPLY (
    SELECT cc.correo
    FROM clientes_correos cc
    WHERE cc.cliente_id = c.cliente_id
    ORDER BY cc.cliente_correo_id
    FETCH FIRST 1 ROWS ONLY
) cco;

-- 7. v_demanda_servicios
CREATE OR REPLACE VIEW v_demanda_servicios AS
SELECT
    s.servicio_id,
    d.dominio_id,
    s.nombre               AS servicio_nombre,
    COUNT(r.reserva_id)    AS total_reservaciones,
    MAX(r.fecha_inicio)    AS ultima_reserva
FROM servicios s
JOIN dominios d ON d.dominio_id = s.dominio_id
LEFT JOIN reservaciones r ON r.servicio_id = s.servicio_id
GROUP BY s.servicio_id, d.dominio_id, s.nombre;
