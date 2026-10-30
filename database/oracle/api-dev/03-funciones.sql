-- 03-funciones.sql (Oracle)
-- Proyecto: Citari. 6 funciones escalares; port de sqlserver-legacy/05-functions.sql.
-- Re-ejecutable (CREATE OR REPLACE). Las funciones BIT devuelven NUMBER (1/0).

-- 1. fn_generar_codigo_rastreo
-- 'CITARI-' + 6 caracteres del alfabeto sin ambiguos (0/O, 1/I), tomados de
-- 6 bytes aleatorios criptograficos (DBMS_CRYPTO.RANDOMBYTES, byte mod 32).
-- p_semilla se conserva por compatibilidad con el trigger, pero NO se usa:
-- SYS_GUID() es casi secuencial y volvia predecibles los codigos.
-- REQUIERE: GRANT EXECUTE ON SYS.DBMS_CRYPTO TO <usuario>;  (lo da ADMIN/SYS)
CREATE OR REPLACE FUNCTION fn_generar_codigo_rastreo (p_semilla IN RAW)
RETURN VARCHAR2
IS
    c_charset   CONSTANT VARCHAR2(32) := '23456789ABCDEFGHJKLMNPQRSTUVWXYZ';
    v_bytes     RAW(6) := SYS.DBMS_CRYPTO.RANDOMBYTES(6);
    v_resultado VARCHAR2(6) := '';
    v_idx       PLS_INTEGER;
BEGIN
    FOR i IN 1 .. 6 LOOP
        v_idx := MOD(TO_NUMBER(RAWTOHEX(UTL_RAW.SUBSTR(v_bytes, i, 1)), 'XX'), 32);
        v_resultado := v_resultado || SUBSTR(c_charset, v_idx + 1, 1);
    END LOOP;
    RETURN 'CITARI-' || v_resultado;
END fn_generar_codigo_rastreo;
/

-- 2. fn_dominio_activo: 1 si el dominio existe, activo = 1 y estado 'activo'.
CREATE OR REPLACE FUNCTION fn_dominio_activo (p_dominio_id IN NUMBER)
RETURN NUMBER
IS
    v_n NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_n
    FROM dominios d
    JOIN estados_dominios ed ON ed.dominio_estado_id = d.dominio_estado_id
    WHERE d.dominio_id = p_dominio_id
      AND d.activo = 1
      AND ed.nombre = 'activo';
    RETURN CASE WHEN v_n > 0 THEN 1 ELSE 0 END;
END fn_dominio_activo;
/

-- 3. fn_bloque_disponible: 1 si el bloque esta activo y sin reservacion no cancelada.
CREATE OR REPLACE FUNCTION fn_bloque_disponible (p_bloque_id IN NUMBER)
RETURN NUMBER
IS
    v_activo   NUMBER;
    v_ocupado  NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_activo
    FROM bloques_de_disponibilidad b
    WHERE b.bloque_disponibilidad_id = p_bloque_id
      AND b.activo = 1;

    SELECT COUNT(*) INTO v_ocupado
    FROM reservaciones r
    JOIN estados_reservaciones er ON er.estado_reservacion_id = r.estado_reservacion_id
    WHERE r.bloque_disponibilidad_id = p_bloque_id
      AND er.nombre <> 'cancelada';

    RETURN CASE WHEN v_activo > 0 AND v_ocupado = 0 THEN 1 ELSE 0 END;
END fn_bloque_disponible;
/

-- 4. fn_total_reservaciones_por_dominio
CREATE OR REPLACE FUNCTION fn_total_reservaciones_por_dominio (p_dominio_id IN NUMBER)
RETURN NUMBER
IS
    v_total NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_total FROM reservaciones WHERE dominio_id = p_dominio_id;
    RETURN NVL(v_total, 0);
END fn_total_reservaciones_por_dominio;
/

-- 5. fn_total_reservaciones_por_servicio
CREATE OR REPLACE FUNCTION fn_total_reservaciones_por_servicio (p_servicio_id IN NUMBER)
RETURN NUMBER
IS
    v_total NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_total FROM reservaciones WHERE servicio_id = p_servicio_id;
    RETURN NVL(v_total, 0);
END fn_total_reservaciones_por_servicio;
/

-- 6. fn_duracion_reservacion: minutos entre fecha_inicio y fecha_final (NULL si no existe).
CREATE OR REPLACE FUNCTION fn_duracion_reservacion (p_reserva_id IN NUMBER)
RETURN NUMBER
IS
    v_minutos NUMBER;
BEGIN
    SELECT ROUND((CAST(fecha_final AS DATE) - CAST(fecha_inicio AS DATE)) * 1440)
      INTO v_minutos
      FROM reservaciones
     WHERE reserva_id = p_reserva_id;
    RETURN v_minutos;
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        RETURN NULL;
END fn_duracion_reservacion;
/
