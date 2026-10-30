-- 06-triggers.sql (Oracle)
-- Proyecto: Citari. 7 triggers; port de sqlserver-legacy/07-triggers.sql.
-- Se ejecuta DESPUES del seed (el seed inserta codigos de rastreo y registros explicitos).
-- Re-ejecutable (CREATE OR REPLACE).
--   -20043 (409): mas de una reservacion no cancelada apunta al mismo bloque (red de seguridad
--                 sobre el indice unico de bloque_disponibilidad_id).

-- 1. tr_reservaciones_generar_rastreo
CREATE OR REPLACE TRIGGER tr_reservaciones_generar_rastreo
AFTER INSERT ON reservaciones
FOR EACH ROW
BEGIN
    INSERT INTO codigos_de_rastreos (reserva_id, codigo_rastreo, expira_en, activo)
    VALUES (:NEW.reserva_id,
            fn_generar_codigo_rastreo(SYS_GUID()),
            :NEW.creado_en + INTERVAL '30' DAY,
            1);
END;
/

-- 2. tr_reservaciones_auditar_insert
CREATE OR REPLACE TRIGGER tr_reservaciones_auditar_insert
AFTER INSERT ON reservaciones
FOR EACH ROW
DECLARE
    v_estado estados_reservaciones.nombre%TYPE;
BEGIN
    SELECT nombre INTO v_estado
      FROM estados_reservaciones
     WHERE estado_reservacion_id = :NEW.estado_reservacion_id;

    INSERT INTO registros
        (dominio_id, dueno_id, superadmin_id, accion, nombre_entidad, entidad_id, valor_anterior, nuevo_valor)
    VALUES
        (:NEW.dominio_id, NULL, NULL, 'reserva_creada', 'reservaciones', :NEW.reserva_id, NULL,
         'estado=' || v_estado
         || ', fecha_inicio=' || TO_CHAR(:NEW.fecha_inicio, 'YYYY-MM-DD HH24:MI:SS')
         || ', fecha_final='  || TO_CHAR(:NEW.fecha_final,  'YYYY-MM-DD HH24:MI:SS'));
END;
/

-- 3. tr_reservaciones_auditar_update (solo cuando cambia el estado)
CREATE OR REPLACE TRIGGER tr_reservaciones_auditar_update
AFTER UPDATE OF estado_reservacion_id ON reservaciones
FOR EACH ROW
WHEN (OLD.estado_reservacion_id <> NEW.estado_reservacion_id)
DECLARE
    v_old estados_reservaciones.nombre%TYPE;
    v_new estados_reservaciones.nombre%TYPE;
BEGIN
    SELECT nombre INTO v_old FROM estados_reservaciones WHERE estado_reservacion_id = :OLD.estado_reservacion_id;
    SELECT nombre INTO v_new FROM estados_reservaciones WHERE estado_reservacion_id = :NEW.estado_reservacion_id;

    INSERT INTO registros
        (dominio_id, dueno_id, superadmin_id, accion, nombre_entidad, entidad_id, valor_anterior, nuevo_valor)
    VALUES
        (:NEW.dominio_id, NULL, NULL, 'reserva_actualizada', 'reservaciones', :NEW.reserva_id, v_old, v_new);
END;
/

-- 4. tr_dominios_actualizado_en
CREATE OR REPLACE TRIGGER tr_dominios_actualizado_en
BEFORE UPDATE ON dominios
FOR EACH ROW
BEGIN
    :NEW.actualizado_en := SYS_EXTRACT_UTC(SYSTIMESTAMP);
END;
/

-- 5. tr_servicios_actualizado_en
CREATE OR REPLACE TRIGGER tr_servicios_actualizado_en
BEFORE UPDATE ON servicios
FOR EACH ROW
BEGIN
    :NEW.actualizado_en := SYS_EXTRACT_UTC(SYSTIMESTAMP);
END;
/

-- 6. tr_prevenir_doble_reservacion (compound: evita ORA-04091 al consultar reservaciones)
CREATE OR REPLACE TRIGGER tr_prevenir_doble_reservacion
FOR INSERT OR UPDATE ON reservaciones
COMPOUND TRIGGER
    TYPE t_ids IS TABLE OF NUMBER INDEX BY PLS_INTEGER;
    g_bloques t_ids;

    AFTER EACH ROW IS
    BEGIN
        IF :NEW.bloque_disponibilidad_id IS NOT NULL THEN
            g_bloques(g_bloques.COUNT + 1) := :NEW.bloque_disponibilidad_id;
        END IF;
    END AFTER EACH ROW;

    AFTER STATEMENT IS
        v_n NUMBER;
    BEGIN
        FOR i IN 1 .. g_bloques.COUNT LOOP
            SELECT COUNT(*) INTO v_n
              FROM reservaciones r
              JOIN estados_reservaciones er ON er.estado_reservacion_id = r.estado_reservacion_id
             WHERE r.bloque_disponibilidad_id = g_bloques(i)
               AND er.nombre <> 'cancelada';
            IF v_n > 1 THEN
                g_bloques.DELETE;
                RAISE_APPLICATION_ERROR(-20043, 'Conflicto: mas de una reservacion no cancelada apunta al mismo bloque de disponibilidad.');
            END IF;
        END LOOP;
        g_bloques.DELETE;
    END AFTER STATEMENT;
END tr_prevenir_doble_reservacion;
/

-- 7. tr_liberar_bloque_al_cancelar
-- (a) al pasar a 'cancelada': reactiva el bloque y desvincula la reserva (NEW.bloque := NULL).
-- (b) al reagendar (cambia el bloque): reactiva el bloque ANTERIOR.
CREATE OR REPLACE TRIGGER tr_liberar_bloque_al_cancelar
BEFORE UPDATE ON reservaciones
FOR EACH ROW
DECLARE
    v_cancelada_id NUMBER;
BEGIN
    IF :OLD.bloque_disponibilidad_id IS NULL THEN
        RETURN;
    END IF;

    SELECT estado_reservacion_id INTO v_cancelada_id
      FROM estados_reservaciones WHERE nombre = 'cancelada';

    IF :NEW.estado_reservacion_id = v_cancelada_id
       AND :OLD.estado_reservacion_id <> v_cancelada_id THEN
        UPDATE bloques_de_disponibilidad
           SET activo = 1, actualizado_en = SYS_EXTRACT_UTC(SYSTIMESTAMP)
         WHERE bloque_disponibilidad_id = :OLD.bloque_disponibilidad_id;
        :NEW.bloque_disponibilidad_id := NULL;
    ELSIF :NEW.bloque_disponibilidad_id IS NOT NULL
          AND :NEW.bloque_disponibilidad_id <> :OLD.bloque_disponibilidad_id THEN
        UPDATE bloques_de_disponibilidad
           SET activo = 1, actualizado_en = SYS_EXTRACT_UTC(SYSTIMESTAMP)
         WHERE bloque_disponibilidad_id = :OLD.bloque_disponibilidad_id;
    END IF;
END;
/
