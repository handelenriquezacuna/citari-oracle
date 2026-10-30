-- 05-procedimientos.sql (Oracle)
-- Proyecto: Citari. 13 procedimientos; port de sqlserver-legacy/04-procedures.sql.
-- Re-ejecutable (CREATE OR REPLACE). Sin COMMIT/ROLLBACK: la API controla la transaccion.
--
-- Errores: RAISE_APPLICATION_ERROR(-(20000 + (n - 50000)), mensaje), p. ej. 50040 -> -20040.
--   50001-50019 validacion (400) | 50020-50039 no encontrado (404) | 50040-50059 conflicto (409)
-- Los procedimientos NO insertan codigos_de_rastreos/registros ni reactivan bloques:
-- eso lo hacen los triggers (06-triggers.sql).

-- 1. sp_crear_dominio
CREATE OR REPLACE PROCEDURE sp_crear_dominio (
    p_tipo_negocio_id IN  NUMBER,
    p_nombre          IN  VARCHAR2,
    p_slug            IN  VARCHAR2,
    p_correo          IN  VARCHAR2,
    p_telefono        IN  VARCHAR2 DEFAULT NULL,
    p_descripcion     IN  VARCHAR2 DEFAULT NULL,
    p_logo_url        IN  VARCHAR2 DEFAULT NULL,
    p_mensaje_publico IN  VARCHAR2 DEFAULT NULL,
    p_dominio_id      OUT NUMBER
) AS
    v_n                  NUMBER;
    v_estado_pendiente_id NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_n FROM tipos_negocios WHERE tipo_negocio_id = p_tipo_negocio_id;
    IF v_n = 0 THEN
        RAISE_APPLICATION_ERROR(-20020, 'El tipo de negocio especificado no existe.');
    END IF;

    SELECT COUNT(*) INTO v_n FROM dominios WHERE slug = p_slug;
    IF v_n > 0 THEN
        RAISE_APPLICATION_ERROR(-20002, 'El slug ya esta en uso por otro dominio.');
    END IF;

    SELECT dominio_estado_id INTO v_estado_pendiente_id
      FROM estados_dominios WHERE nombre = 'pendiente';

    INSERT INTO dominios
        (tipo_negocio_id, dominio_estado_id, nombre, slug, descripcion, logo_url, mensaje_publico)
    VALUES
        (p_tipo_negocio_id, v_estado_pendiente_id, p_nombre, p_slug, p_descripcion, p_logo_url, p_mensaje_publico)
    RETURNING dominio_id INTO p_dominio_id;

    INSERT INTO dominios_correos (dominio_id, correo) VALUES (p_dominio_id, p_correo);
    IF p_telefono IS NOT NULL THEN
        INSERT INTO dominios_telefonos (dominio_id, telefono) VALUES (p_dominio_id, p_telefono);
    END IF;
EXCEPTION
    WHEN DUP_VAL_ON_INDEX THEN
        RAISE_APPLICATION_ERROR(-20002, 'El slug ya esta en uso por otro dominio.');
END sp_crear_dominio;
/

-- 2. sp_crear_dueno
CREATE OR REPLACE PROCEDURE sp_crear_dueno (
    p_dominio_id            IN  NUMBER,
    p_nombre                IN  VARCHAR2,
    p_apellido_1            IN  VARCHAR2,
    p_apellido_2            IN  VARCHAR2 DEFAULT NULL,
    p_correo                IN  VARCHAR2,
    p_contrasena_encriptada IN  VARCHAR2,
    p_telefono              IN  VARCHAR2 DEFAULT NULL,
    p_dueno_id              OUT NUMBER
) AS
    v_n NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_n FROM dominios WHERE dominio_id = p_dominio_id;
    IF v_n = 0 THEN
        RAISE_APPLICATION_ERROR(-20021, 'El dominio especificado no existe.');
    END IF;

    INSERT INTO duenos_de_dominios
        (dominio_id, nombre, apellido_1, apellido_2, contrasena_encriptada)
    VALUES
        (p_dominio_id, p_nombre, p_apellido_1, p_apellido_2, p_contrasena_encriptada)
    RETURNING dueno_id INTO p_dueno_id;

    INSERT INTO duenos_de_dominios_correos (dueno_id, correo) VALUES (p_dueno_id, p_correo);
    IF p_telefono IS NOT NULL THEN
        INSERT INTO duenos_de_dominios_telefonos (dueno_id, telefono) VALUES (p_dueno_id, p_telefono);
    END IF;
END sp_crear_dueno;
/

-- 3. sp_activar_dominio
CREATE OR REPLACE PROCEDURE sp_activar_dominio (
    p_dominio_id    IN NUMBER,
    p_superadmin_id IN NUMBER
) AS
    v_n NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_n FROM dominios WHERE dominio_id = p_dominio_id;
    IF v_n = 0 THEN
        RAISE_APPLICATION_ERROR(-20021, 'El dominio especificado no existe.');
    END IF;

    SELECT COUNT(*) INTO v_n FROM superadmins WHERE superadmin_id = p_superadmin_id;
    IF v_n = 0 THEN
        RAISE_APPLICATION_ERROR(-20022, 'El superadmin especificado no existe.');
    END IF;

    UPDATE dominios
       SET dominio_estado_id = (SELECT dominio_estado_id FROM estados_dominios WHERE nombre = 'activo'),
           actualizado_en    = SYS_EXTRACT_UTC(SYSTIMESTAMP)
     WHERE dominio_id = p_dominio_id;
END sp_activar_dominio;
/

-- 4. sp_suspender_dominio
CREATE OR REPLACE PROCEDURE sp_suspender_dominio (
    p_dominio_id    IN NUMBER,
    p_superadmin_id IN NUMBER
) AS
    v_n NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_n FROM dominios WHERE dominio_id = p_dominio_id;
    IF v_n = 0 THEN
        RAISE_APPLICATION_ERROR(-20021, 'El dominio especificado no existe.');
    END IF;

    SELECT COUNT(*) INTO v_n FROM superadmins WHERE superadmin_id = p_superadmin_id;
    IF v_n = 0 THEN
        RAISE_APPLICATION_ERROR(-20022, 'El superadmin especificado no existe.');
    END IF;

    UPDATE dominios
       SET dominio_estado_id = (SELECT dominio_estado_id FROM estados_dominios WHERE nombre = 'suspendido'),
           actualizado_en    = SYS_EXTRACT_UTC(SYSTIMESTAMP)
     WHERE dominio_id = p_dominio_id;
END sp_suspender_dominio;
/

-- 5. sp_crear_servicio
CREATE OR REPLACE PROCEDURE sp_crear_servicio (
    p_dominio_id       IN  NUMBER,
    p_categoria_id     IN  NUMBER,
    p_nombre           IN  VARCHAR2,
    p_descripcion      IN  VARCHAR2 DEFAULT NULL,
    p_duracion_minutos IN  NUMBER,
    p_precio           IN  NUMBER   DEFAULT NULL,
    p_mostrar_precio   IN  NUMBER   DEFAULT 0,
    p_servicio_id      OUT NUMBER
) AS
    v_n NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_n FROM dominios WHERE dominio_id = p_dominio_id;
    IF v_n = 0 THEN
        RAISE_APPLICATION_ERROR(-20021, 'El dominio especificado no existe.');
    END IF;

    SELECT COUNT(*) INTO v_n FROM categorias_servicios
     WHERE categoria_id = p_categoria_id AND dominio_id = p_dominio_id;
    IF v_n = 0 THEN
        RAISE_APPLICATION_ERROR(-20023, 'La categoria no existe o no pertenece al dominio.');
    END IF;

    INSERT INTO servicios
        (dominio_id, categoria_id, nombre, descripcion, duracion_minutos, precio, mostrar_precio)
    VALUES
        (p_dominio_id, p_categoria_id, p_nombre, p_descripcion, p_duracion_minutos, p_precio, NVL(p_mostrar_precio, 0))
    RETURNING servicio_id INTO p_servicio_id;
END sp_crear_servicio;
/

-- 6. sp_actualizar_servicio (patron COALESCE: NULL = sin cambio)
CREATE OR REPLACE PROCEDURE sp_actualizar_servicio (
    p_servicio_id      IN NUMBER,
    p_dominio_id       IN NUMBER,
    p_categoria_id     IN NUMBER   DEFAULT NULL,
    p_nombre           IN VARCHAR2 DEFAULT NULL,
    p_descripcion      IN VARCHAR2 DEFAULT NULL,
    p_duracion_minutos IN NUMBER   DEFAULT NULL,
    p_precio           IN NUMBER   DEFAULT NULL,
    p_mostrar_precio   IN NUMBER   DEFAULT NULL,
    p_activo           IN NUMBER   DEFAULT NULL
) AS
    v_n NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_n FROM servicios
     WHERE servicio_id = p_servicio_id AND dominio_id = p_dominio_id;
    IF v_n = 0 THEN
        RAISE_APPLICATION_ERROR(-20024, 'El servicio no existe o no pertenece al dominio.');
    END IF;

    IF p_categoria_id IS NOT NULL THEN
        SELECT COUNT(*) INTO v_n FROM categorias_servicios
         WHERE categoria_id = p_categoria_id AND dominio_id = p_dominio_id;
        IF v_n = 0 THEN
            RAISE_APPLICATION_ERROR(-20023, 'La categoria no existe o no pertenece al dominio.');
        END IF;
    END IF;

    UPDATE servicios
       SET categoria_id     = COALESCE(p_categoria_id, categoria_id),
           nombre           = COALESCE(p_nombre, nombre),
           descripcion      = COALESCE(TO_CLOB(p_descripcion), descripcion),
           duracion_minutos = COALESCE(p_duracion_minutos, duracion_minutos),
           precio           = COALESCE(p_precio, precio),
           mostrar_precio   = COALESCE(p_mostrar_precio, mostrar_precio),
           activo           = COALESCE(p_activo, activo),
           actualizado_en   = SYS_EXTRACT_UTC(SYSTIMESTAMP)
     WHERE servicio_id = p_servicio_id AND dominio_id = p_dominio_id;
END sp_actualizar_servicio;
/

-- 7. sp_crear_bloque_disponibilidad
CREATE OR REPLACE PROCEDURE sp_crear_bloque_disponibilidad (
    p_dominio_id      IN  NUMBER,
    p_localidad_id    IN  NUMBER,
    p_fecha_de_bloque IN  DATE,
    p_fecha_inicio    IN  TIMESTAMP,
    p_fecha_final     IN  TIMESTAMP,
    p_bloque_id       OUT NUMBER
) AS
    v_n NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_n FROM dominios WHERE dominio_id = p_dominio_id;
    IF v_n = 0 THEN
        RAISE_APPLICATION_ERROR(-20021, 'El dominio especificado no existe.');
    END IF;

    SELECT COUNT(*) INTO v_n FROM localidades
     WHERE localidad_id = p_localidad_id AND dominio_id = p_dominio_id;
    IF v_n = 0 THEN
        RAISE_APPLICATION_ERROR(-20025, 'La localidad no existe o no pertenece al dominio.');
    END IF;

    IF p_fecha_inicio >= p_fecha_final THEN
        RAISE_APPLICATION_ERROR(-20004, 'La fecha de inicio del bloque debe ser anterior a la fecha final.');
    END IF;

    SELECT COUNT(*) INTO v_n FROM bloques_de_disponibilidad
     WHERE localidad_id = p_localidad_id
       AND activo = 1
       AND fecha_inicio < p_fecha_final
       AND fecha_final  > p_fecha_inicio;
    IF v_n > 0 THEN
        RAISE_APPLICATION_ERROR(-20041, 'El bloque se solapa con un bloque activo existente en la misma localidad.');
    END IF;

    INSERT INTO bloques_de_disponibilidad
        (dominio_id, localidad_id, fecha_de_bloque, fecha_inicio, fecha_final)
    VALUES
        (p_dominio_id, p_localidad_id, p_fecha_de_bloque, p_fecha_inicio, p_fecha_final)
    RETURNING bloque_disponibilidad_id INTO p_bloque_id;
END sp_crear_bloque_disponibilidad;
/

-- 8. sp_crear_cliente: crea o reutiliza cliente por (dominio_id, correo)
CREATE OR REPLACE PROCEDURE sp_crear_cliente (
    p_dominio_id IN  NUMBER,
    p_nombre     IN  VARCHAR2,
    p_apellido_1 IN  VARCHAR2,
    p_apellido_2 IN  VARCHAR2 DEFAULT NULL,
    p_correo     IN  VARCHAR2,
    p_telefono   IN  VARCHAR2,
    p_notas      IN  VARCHAR2 DEFAULT NULL,
    p_cliente_id OUT NUMBER
) AS
    v_n NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_n FROM dominios WHERE dominio_id = p_dominio_id;
    IF v_n = 0 THEN
        RAISE_APPLICATION_ERROR(-20021, 'El dominio especificado no existe.');
    END IF;

    p_cliente_id := NULL;
    BEGIN
        SELECT c.cliente_id INTO p_cliente_id
          FROM clientes c
          JOIN clientes_correos cc ON cc.cliente_id = c.cliente_id
         WHERE c.dominio_id = p_dominio_id AND cc.correo = p_correo
         ORDER BY c.cliente_id
         FETCH FIRST 1 ROWS ONLY;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            p_cliente_id := NULL;
    END;

    IF p_cliente_id IS NULL THEN
        INSERT INTO clientes (dominio_id, nombre, apellido_1, apellido_2, notas)
        VALUES (p_dominio_id, p_nombre, p_apellido_1, p_apellido_2, p_notas)
        RETURNING cliente_id INTO p_cliente_id;

        INSERT INTO clientes_correos (cliente_id, correo) VALUES (p_cliente_id, p_correo);
        INSERT INTO clientes_telefonos (cliente_id, telefono) VALUES (p_cliente_id, p_telefono);
    END IF;
END sp_crear_cliente;
/

-- 9. sp_crear_reservacion: bloqueo pesimista del bloque (FOR UPDATE) contra doble reserva.
CREATE OR REPLACE PROCEDURE sp_crear_reservacion (
    p_dominio_id               IN  NUMBER,
    p_servicio_id              IN  NUMBER,
    p_localidad_id             IN  NUMBER,
    p_bloque_disponibilidad_id IN  NUMBER,
    p_cliente_id               IN  NUMBER   DEFAULT NULL,
    p_cliente_nombre           IN  VARCHAR2 DEFAULT NULL,
    p_cliente_apellido_1       IN  VARCHAR2 DEFAULT NULL,
    p_cliente_apellido_2       IN  VARCHAR2 DEFAULT NULL,
    p_cliente_correo           IN  VARCHAR2 DEFAULT NULL,
    p_cliente_telefono         IN  VARCHAR2 DEFAULT NULL,
    p_cliente_notas            IN  VARCHAR2 DEFAULT NULL,
    p_nota_cliente             IN  VARCHAR2 DEFAULT NULL,
    p_reserva_id               OUT NUMBER
) AS
    v_n                  NUMBER;
    v_cliente_id         NUMBER := p_cliente_id;
    v_dominio_estado_id  NUMBER;
    v_estado_activo_id   NUMBER;
    v_bloque_encontrado  BOOLEAN;
    v_bloque_activo      NUMBER;
    v_bloque_dominio_id  NUMBER;
    v_bloque_localidad_id NUMBER;
    v_fecha_inicio       TIMESTAMP;
    v_fecha_final        TIMESTAMP;
    CURSOR c_bloque IS
        SELECT activo, dominio_id, localidad_id, fecha_inicio, fecha_final
          FROM bloques_de_disponibilidad
         WHERE bloque_disponibilidad_id = p_bloque_disponibilidad_id
           FOR UPDATE;
BEGIN
    IF v_cliente_id IS NULL
       AND (p_cliente_nombre IS NULL OR p_cliente_apellido_1 IS NULL
            OR p_cliente_correo IS NULL OR p_cliente_telefono IS NULL) THEN
        RAISE_APPLICATION_ERROR(-20005, 'Debe proporcionar cliente_id o los datos completos del cliente (nombre, apellido_1, correo, telefono).');
    END IF;

    BEGIN
        SELECT dominio_estado_id INTO v_dominio_estado_id
          FROM dominios WHERE dominio_id = p_dominio_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RAISE_APPLICATION_ERROR(-20021, 'El dominio especificado no existe.');
    END;

    SELECT dominio_estado_id INTO v_estado_activo_id
      FROM estados_dominios WHERE nombre = 'activo';
    IF v_dominio_estado_id <> v_estado_activo_id THEN
        RAISE_APPLICATION_ERROR(-20001, 'El dominio no se encuentra activo.');
    END IF;

    SELECT COUNT(*) INTO v_n FROM servicios
     WHERE servicio_id = p_servicio_id AND dominio_id = p_dominio_id;
    IF v_n = 0 THEN
        RAISE_APPLICATION_ERROR(-20024, 'El servicio no existe o no pertenece al dominio.');
    END IF;

    SELECT COUNT(*) INTO v_n FROM localidades
     WHERE localidad_id = p_localidad_id AND dominio_id = p_dominio_id;
    IF v_n = 0 THEN
        RAISE_APPLICATION_ERROR(-20025, 'La localidad no existe o no pertenece al dominio.');
    END IF;

    IF v_cliente_id IS NOT NULL THEN
        SELECT COUNT(*) INTO v_n FROM clientes
         WHERE cliente_id = v_cliente_id AND dominio_id = p_dominio_id;
        IF v_n = 0 THEN
            RAISE_APPLICATION_ERROR(-20027, 'El cliente no existe o no pertenece al dominio.');
        END IF;
    ELSE
        sp_crear_cliente(
            p_dominio_id => p_dominio_id,
            p_nombre     => p_cliente_nombre,
            p_apellido_1 => p_cliente_apellido_1,
            p_apellido_2 => p_cliente_apellido_2,
            p_correo     => p_cliente_correo,
            p_telefono   => p_cliente_telefono,
            p_notas      => p_cliente_notas,
            p_cliente_id => v_cliente_id);
    END IF;

    OPEN c_bloque;
    FETCH c_bloque INTO v_bloque_activo, v_bloque_dominio_id, v_bloque_localidad_id,
                        v_fecha_inicio, v_fecha_final;
    v_bloque_encontrado := c_bloque%FOUND;
    CLOSE c_bloque;

    IF NOT v_bloque_encontrado THEN
        RAISE_APPLICATION_ERROR(-20026, 'El bloque de disponibilidad no existe.');
    END IF;

    IF v_bloque_dominio_id <> p_dominio_id OR v_bloque_localidad_id <> p_localidad_id THEN
        RAISE_APPLICATION_ERROR(-20026, 'El bloque de disponibilidad no pertenece al dominio o a la localidad indicados.');
    END IF;

    IF v_bloque_activo = 0 THEN
        RAISE_APPLICATION_ERROR(-20040, 'El bloque de disponibilidad ya esta ocupado.');
    END IF;

    SELECT COUNT(*) INTO v_n
      FROM reservaciones
     WHERE bloque_disponibilidad_id = p_bloque_disponibilidad_id
       AND estado_reservacion_id <> (SELECT estado_reservacion_id FROM estados_reservaciones WHERE nombre = 'cancelada');
    IF v_n > 0 THEN
        RAISE_APPLICATION_ERROR(-20040, 'Ya existe una reservacion activa para este bloque de disponibilidad.');
    END IF;

    BEGIN
        INSERT INTO reservaciones
            (dominio_id, cliente_id, servicio_id, localidad_id, bloque_disponibilidad_id,
             estado_reservacion_id, fecha_inicio, fecha_final, nota_cliente)
        VALUES
            (p_dominio_id, v_cliente_id, p_servicio_id, p_localidad_id, p_bloque_disponibilidad_id,
             (SELECT estado_reservacion_id FROM estados_reservaciones WHERE nombre = 'pendiente'),
             v_fecha_inicio, v_fecha_final, p_nota_cliente)
        RETURNING reserva_id INTO p_reserva_id;
    EXCEPTION
        WHEN DUP_VAL_ON_INDEX THEN
            RAISE_APPLICATION_ERROR(-20040, 'Ya existe una reservacion activa para este bloque de disponibilidad.');
    END;

    UPDATE bloques_de_disponibilidad
       SET activo = 0, actualizado_en = SYS_EXTRACT_UTC(SYSTIMESTAMP)
     WHERE bloque_disponibilidad_id = p_bloque_disponibilidad_id;
END sp_crear_reservacion;
/

-- 10. sp_confirmar_reservacion
CREATE OR REPLACE PROCEDURE sp_confirmar_reservacion (
    p_reserva_id IN NUMBER,
    p_dominio_id IN NUMBER
) AS
    v_estado_actual_id NUMBER;
    v_pendiente_id     NUMBER;
    v_reagendada_id    NUMBER;
BEGIN
    BEGIN
        SELECT estado_reservacion_id INTO v_estado_actual_id
          FROM reservaciones
         WHERE reserva_id = p_reserva_id AND dominio_id = p_dominio_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RAISE_APPLICATION_ERROR(-20028, 'La reservacion no existe o no pertenece al dominio.');
    END;

    SELECT estado_reservacion_id INTO v_pendiente_id  FROM estados_reservaciones WHERE nombre = 'pendiente';
    SELECT estado_reservacion_id INTO v_reagendada_id FROM estados_reservaciones WHERE nombre = 'reagendada';

    IF v_estado_actual_id NOT IN (v_pendiente_id, v_reagendada_id) THEN
        RAISE_APPLICATION_ERROR(-20003, 'El estado actual de la reservacion no permite confirmarla.');
    END IF;

    UPDATE reservaciones
       SET estado_reservacion_id = (SELECT estado_reservacion_id FROM estados_reservaciones WHERE nombre = 'confirmada'),
           actualizado_en        = SYS_EXTRACT_UTC(SYSTIMESTAMP)
     WHERE reserva_id = p_reserva_id AND dominio_id = p_dominio_id;
END sp_confirmar_reservacion;
/

-- 11. sp_cancelar_reservacion (p_dominio_id opcional: flujo publico por codigo de rastreo)
CREATE OR REPLACE PROCEDURE sp_cancelar_reservacion (
    p_reserva_id IN NUMBER,
    p_dominio_id IN NUMBER DEFAULT NULL
) AS
    v_estado_actual_id NUMBER;
    v_cancelada_id     NUMBER;
    v_completada_id    NUMBER;
BEGIN
    BEGIN
        SELECT estado_reservacion_id INTO v_estado_actual_id
          FROM reservaciones
         WHERE reserva_id = p_reserva_id
           AND (p_dominio_id IS NULL OR dominio_id = p_dominio_id);
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RAISE_APPLICATION_ERROR(-20028, 'La reservacion no existe o no pertenece al dominio.');
    END;

    SELECT estado_reservacion_id INTO v_cancelada_id  FROM estados_reservaciones WHERE nombre = 'cancelada';
    SELECT estado_reservacion_id INTO v_completada_id FROM estados_reservaciones WHERE nombre = 'completada';

    IF v_estado_actual_id IN (v_cancelada_id, v_completada_id) THEN
        RAISE_APPLICATION_ERROR(-20003, 'El estado actual de la reservacion no permite cancelarla.');
    END IF;

    -- La liberacion del bloque (activo = 1) la realiza tr_liberar_bloque_al_cancelar.
    UPDATE reservaciones
       SET estado_reservacion_id = v_cancelada_id,
           actualizado_en        = SYS_EXTRACT_UTC(SYSTIMESTAMP)
     WHERE reserva_id = p_reserva_id
       AND (p_dominio_id IS NULL OR dominio_id = p_dominio_id);
END sp_cancelar_reservacion;
/

-- 12. sp_reagendar_reservacion: mueve la reserva a otro bloque con FOR UPDATE.
CREATE OR REPLACE PROCEDURE sp_reagendar_reservacion (
    p_reserva_id      IN NUMBER,
    p_dominio_id      IN NUMBER,
    p_nuevo_bloque_id IN NUMBER
) AS
    v_n                   NUMBER;
    v_estado_actual_id    NUMBER;
    v_localidad_id        NUMBER;
    v_cancelada_id        NUMBER;
    v_completada_id       NUMBER;
    v_bloque_encontrado   BOOLEAN;
    v_bloque_activo       NUMBER;
    v_bloque_dominio_id   NUMBER;
    v_bloque_localidad_id NUMBER;
    v_fecha_inicio        TIMESTAMP;
    v_fecha_final         TIMESTAMP;
    CURSOR c_bloque IS
        SELECT activo, dominio_id, localidad_id, fecha_inicio, fecha_final
          FROM bloques_de_disponibilidad
         WHERE bloque_disponibilidad_id = p_nuevo_bloque_id
           FOR UPDATE;
BEGIN
    BEGIN
        SELECT estado_reservacion_id, localidad_id
          INTO v_estado_actual_id, v_localidad_id
          FROM reservaciones
         WHERE reserva_id = p_reserva_id AND dominio_id = p_dominio_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RAISE_APPLICATION_ERROR(-20028, 'La reservacion no existe o no pertenece al dominio.');
    END;

    SELECT estado_reservacion_id INTO v_cancelada_id  FROM estados_reservaciones WHERE nombre = 'cancelada';
    SELECT estado_reservacion_id INTO v_completada_id FROM estados_reservaciones WHERE nombre = 'completada';

    IF v_estado_actual_id IN (v_cancelada_id, v_completada_id) THEN
        RAISE_APPLICATION_ERROR(-20003, 'El estado actual de la reservacion no permite reagendarla.');
    END IF;

    OPEN c_bloque;
    FETCH c_bloque INTO v_bloque_activo, v_bloque_dominio_id, v_bloque_localidad_id,
                        v_fecha_inicio, v_fecha_final;
    v_bloque_encontrado := c_bloque%FOUND;
    CLOSE c_bloque;

    IF NOT v_bloque_encontrado THEN
        RAISE_APPLICATION_ERROR(-20026, 'El nuevo bloque de disponibilidad no existe.');
    END IF;

    IF v_bloque_dominio_id <> p_dominio_id OR v_bloque_localidad_id <> v_localidad_id THEN
        RAISE_APPLICATION_ERROR(-20026, 'El nuevo bloque de disponibilidad no pertenece al dominio o a la localidad de la reservacion.');
    END IF;

    IF v_bloque_activo = 0 THEN
        RAISE_APPLICATION_ERROR(-20042, 'El nuevo bloque de disponibilidad ya esta ocupado.');
    END IF;

    SELECT COUNT(*) INTO v_n
      FROM reservaciones
     WHERE bloque_disponibilidad_id = p_nuevo_bloque_id
       AND estado_reservacion_id <> v_cancelada_id;
    IF v_n > 0 THEN
        RAISE_APPLICATION_ERROR(-20042, 'Ya existe una reservacion activa para el nuevo bloque de disponibilidad.');
    END IF;

    -- La liberacion del bloque ANTERIOR la realiza tr_liberar_bloque_al_cancelar.
    BEGIN
        UPDATE reservaciones
           SET bloque_disponibilidad_id = p_nuevo_bloque_id,
               fecha_inicio             = v_fecha_inicio,
               fecha_final              = v_fecha_final,
               estado_reservacion_id    = (SELECT estado_reservacion_id FROM estados_reservaciones WHERE nombre = 'reagendada'),
               actualizado_en           = SYS_EXTRACT_UTC(SYSTIMESTAMP)
         WHERE reserva_id = p_reserva_id AND dominio_id = p_dominio_id;
    EXCEPTION
        WHEN DUP_VAL_ON_INDEX THEN
            RAISE_APPLICATION_ERROR(-20040, 'Ya existe una reservacion activa para el nuevo bloque de disponibilidad.');
    END;

    UPDATE bloques_de_disponibilidad
       SET activo = 0, actualizado_en = SYS_EXTRACT_UTC(SYSTIMESTAMP)
     WHERE bloque_disponibilidad_id = p_nuevo_bloque_id;
END sp_reagendar_reservacion;
/

-- 13. sp_completar_reservacion
CREATE OR REPLACE PROCEDURE sp_completar_reservacion (
    p_reserva_id IN NUMBER,
    p_dominio_id IN NUMBER
) AS
    v_estado_actual_id NUMBER;
    v_confirmada_id    NUMBER;
BEGIN
    BEGIN
        SELECT estado_reservacion_id INTO v_estado_actual_id
          FROM reservaciones
         WHERE reserva_id = p_reserva_id AND dominio_id = p_dominio_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RAISE_APPLICATION_ERROR(-20028, 'La reservacion no existe o no pertenece al dominio.');
    END;

    SELECT estado_reservacion_id INTO v_confirmada_id FROM estados_reservaciones WHERE nombre = 'confirmada';
    IF v_estado_actual_id <> v_confirmada_id THEN
        RAISE_APPLICATION_ERROR(-20003, 'El estado actual de la reservacion no permite completarla.');
    END IF;

    UPDATE reservaciones
       SET estado_reservacion_id = (SELECT estado_reservacion_id FROM estados_reservaciones WHERE nombre = 'completada'),
           actualizado_en        = SYS_EXTRACT_UTC(SYSTIMESTAMP)
     WHERE reserva_id = p_reserva_id AND dominio_id = p_dominio_id;
END sp_completar_reservacion;
/
