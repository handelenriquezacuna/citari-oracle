-- Defensa final SC-503 - Citari sobre Oracle Autonomous Database
-- Grupo 3
--
-- Cómo lo usamos: conexión citari_ADMIN en SQL Developer, abrir este archivo y F5.
-- Se puede correr todo de una vez o ir seleccionando cada bloque y F5.
-- Nada de esto cambia los datos de CITARI: las pruebas de escritura terminan en ROLLBACK
-- y el índice que apagamos en la parte de rendimiento queda encendido al final.

SET SERVEROUTPUT ON
SET PAGESIZE 200
SET LINESIZE 220
SET FEEDBACK OFF
SET VERIFY OFF
WHENEVER SQLERROR CONTINUE


-- =========================================================================
-- 1. ¿Dónde estamos?
-- =========================================================================

SELECT banner_full AS motor FROM v$version;

SELECT USER AS conectado_como,
       SYS_CONTEXT('USERENV', 'DB_NAME') AS base,
       SYS_CONTEXT('USERENV', 'NETWORK_PROTOCOL') AS protocolo
  FROM dual;

-- Los tres esquemas del proyecto: la app (CITARI), la llave de cifrado (CITARI_SEC)
-- y la copia restaurada del respaldo (CITARI_RESTORE).
SELECT owner AS esquema, COUNT(*) AS objetos
  FROM dba_objects
 WHERE owner IN ('CITARI', 'CITARI_SEC', 'CITARI_RESTORE')
 GROUP BY owner
 ORDER BY owner;


-- =========================================================================
-- 2. El modelo y los datos
-- =========================================================================

-- El curso pide mínimo 10 tablas y entre 50 y 150 filas por tabla.
-- Nosotros tenemos 24 tablas y 1.500 filas (las PERF_ y la tabla cifrada no cuentan,
-- son de las pruebas de rendimiento y de seguridad).
DECLARE
  v_filas  NUMBER;
  v_total  NUMBER := 0;
  v_tablas PLS_INTEGER := 0;
BEGIN
  FOR t IN (SELECT table_name
              FROM dba_tables
             WHERE owner = 'CITARI'
               AND table_name NOT LIKE 'PERF\_%' ESCAPE '\'
               AND table_name NOT LIKE 'BIN$%'
               AND table_name <> 'CLIENTES_DATOS_SENSIBLES'
               AND table_name NOT IN (SELECT mview_name FROM dba_mviews WHERE owner = 'CITARI')
             ORDER BY table_name)
  LOOP
    EXECUTE IMMEDIATE 'SELECT COUNT(*) FROM citari."' || t.table_name || '"' INTO v_filas;
    v_total  := v_total + v_filas;
    v_tablas := v_tablas + 1;
    DBMS_OUTPUT.PUT_LINE(RPAD(t.table_name, 34) || LPAD(v_filas, 6));
  END LOOP;
  DBMS_OUTPUT.PUT_LINE(RPAD('-', 40, '-'));
  DBMS_OUTPUT.PUT_LINE(RPAD(v_tablas || ' tablas', 34) || LPAD(v_total, 6));
END;
/

-- Así se ve una reserva cuando juntamos todo.
SELECT r.reserva_id,
       d.nombre AS negocio,
       c.nombre || ' ' || c.apellido_1 AS cliente,
       s.nombre AS servicio,
       l.nombre AS sede,
       e.nombre AS estado,
       TO_CHAR(r.fecha_inicio, 'YYYY-MM-DD HH24:MI') AS inicio
  FROM citari.reservaciones r
  JOIN citari.dominios d              ON d.dominio_id = r.dominio_id
  JOIN citari.clientes c              ON c.cliente_id = r.cliente_id
  JOIN citari.servicios s             ON s.servicio_id = r.servicio_id
  JOIN citari.localidades l           ON l.localidad_id = r.localidad_id
  JOIN citari.estados_reservaciones e ON e.estado_reservacion_id = r.estado_reservacion_id
 ORDER BY r.reserva_id
 FETCH FIRST 5 ROWS ONLY;

-- Restricciones (P = llave primaria, R = foránea, U = única, C = check)
-- y la lógica en PL/SQL. Inválidos tiene que dar 0 en todo.
SELECT constraint_type AS tipo, COUNT(*) AS cantidad
  FROM dba_constraints
 WHERE owner = 'CITARI'
   AND table_name NOT LIKE 'PERF\_%' ESCAPE '\'
   AND table_name NOT LIKE 'BIN$%'
 GROUP BY constraint_type
 ORDER BY constraint_type;

SELECT object_type AS tipo,
       COUNT(*) AS cantidad,
       SUM(CASE WHEN status <> 'VALID' THEN 1 ELSE 0 END) AS invalidos
  FROM dba_objects
 WHERE owner = 'CITARI'
   AND object_type IN ('TABLE', 'VIEW', 'MATERIALIZED VIEW', 'FUNCTION', 'PROCEDURE', 'TRIGGER', 'INDEX')
   AND object_name NOT LIKE 'BIN$%'
 GROUP BY object_type
 ORDER BY object_type;

-- La regla más importante del negocio: un turno no se puede reservar dos veces.
-- Tomamos una reserva activa e intentamos meter otra en el mismo bloque.
-- Oracle la tiene que rechazar con ORA-00001 (índice único UX_RESERVACIONES_BLOQUE).
SELECT r.reserva_id, r.bloque_disponibilidad_id AS bloque, e.nombre AS estado
  FROM citari.reservaciones r
  JOIN citari.estados_reservaciones e ON e.estado_reservacion_id = r.estado_reservacion_id
 WHERE r.bloque_disponibilidad_id IS NOT NULL
   AND e.nombre <> 'cancelada'
 ORDER BY r.reserva_id
 FETCH FIRST 1 ROWS ONLY;

INSERT INTO citari.reservaciones (dominio_id, cliente_id, servicio_id, localidad_id,
                                  bloque_disponibilidad_id, estado_reservacion_id,
                                  fecha_inicio, fecha_final)
SELECT r.dominio_id, r.cliente_id, r.servicio_id, r.localidad_id,
       r.bloque_disponibilidad_id, r.estado_reservacion_id,
       r.fecha_inicio, r.fecha_final
  FROM citari.reservaciones r
  JOIN citari.estados_reservaciones e ON e.estado_reservacion_id = r.estado_reservacion_id
 WHERE r.bloque_disponibilidad_id IS NOT NULL
   AND e.nombre <> 'cancelada'
 ORDER BY r.reserva_id
 FETCH FIRST 1 ROWS ONLY;
ROLLBACK;


-- =========================================================================
-- 3. Usuarios, roles y auditoría (P1)
-- =========================================================================

-- Dos perfiles: administrativo y operativo. Al tercer intento fallido la cuenta se bloquea.
SELECT profile, resource_name, limit
  FROM dba_profiles
 WHERE profile IN ('PERFIL_ADMINISTRATIVO', 'PERFIL_OPERATIVO')
   AND resource_name IN ('FAILED_LOGIN_ATTEMPTS', 'PASSWORD_LOCK_TIME', 'PASSWORD_LIFE_TIME',
                         'PASSWORD_GRACE_TIME', 'SESSIONS_PER_USER', 'IDLE_TIME',
                         'PASSWORD_VERIFY_FUNCTION')
 ORDER BY profile, resource_name;

-- Sin esto en TRUE los límites de sesiones y de inactividad no se aplicarían.
SELECT name, value FROM v$parameter WHERE name = 'resource_limit';

-- Cuentas del proyecto. CITARI_SEC y CITARI_RESTORE no tienen contraseña: nadie inicia sesión con ellas.
SELECT username, account_status, profile, authentication_type
  FROM dba_users
 WHERE username IN ('CITARI', 'USR_SUPERADMIN', 'USR_DUENO', 'USR_AUDITOR', 'CITARI_SEC', 'CITARI_RESTORE')
 ORDER BY username;

SELECT grantee AS usuario, granted_role AS rol
  FROM dba_role_privs
 WHERE grantee LIKE 'USR\_%' ESCAPE '\'
 ORDER BY grantee, granted_role;

-- Quién puede hacer qué en cada tabla. S = select, I = insert, U = update, D = delete.
-- Vacío quiere decir que ese rol ni siquiera ve la tabla.
SELECT *
  FROM (SELECT table_name, grantee,
               LISTAGG(SUBSTR(privilege, 1, 1), '')
                 WITHIN GROUP (ORDER BY DECODE(privilege, 'SELECT', 1, 'INSERT', 2, 'UPDATE', 3, 'DELETE', 4, 5)) AS p
          FROM dba_tab_privs
         WHERE owner = 'CITARI'
           AND grantee IN ('ROL_SUPERADMIN', 'ROL_DUENO_DOMINIO', 'ROL_AUDITOR')
         GROUP BY table_name, grantee)
 PIVOT (MAX(p) FOR grantee IN ('ROL_SUPERADMIN' AS superadmin,
                               'ROL_DUENO_DOMINIO' AS dueno,
                               'ROL_AUDITOR' AS auditor))
 ORDER BY table_name;

-- Nuestras cuatro políticas de auditoría unificada (las POL_CITARI) y las que ya trae ADB.
SELECT policy_name, enabled_option, entity_name, success, failure
  FROM audit_unified_enabled_policies
 ORDER BY CASE WHEN policy_name LIKE 'POL_CITARI%' THEN 0 ELSE 1 END, policy_name;

-- Lo último que quedó registrado. En CODIGO: 0 = se permitió, 1017 = contraseña mala,
-- 1031 = le faltaba un privilegio, 2004 = intentó leer una tabla sin permiso.
SELECT TO_CHAR(event_timestamp, 'YYYY-MM-DD HH24:MI:SS') AS cuando,
       dbusername AS usuario,
       action_name AS accion,
       object_schema || '.' || object_name AS objeto,
       return_code AS codigo,
       unified_audit_policies AS politica
  FROM unified_audit_trail
 WHERE event_timestamp > SYSTIMESTAMP - INTERVAL '3' DAY
   AND (unified_audit_policies LIKE '%POL_CITARI%' OR (action_name = 'LOGON' AND return_code <> 0))
 ORDER BY event_timestamp DESC
 FETCH FIRST 25 ROWS ONLY;

-- Resumen de lo que se les negó a los usuarios de la app.
SELECT dbusername AS usuario, action_name AS accion, return_code AS codigo, COUNT(*) AS veces
  FROM unified_audit_trail
 WHERE event_timestamp > SYSTIMESTAMP - INTERVAL '3' DAY
   AND return_code <> 0
   AND dbusername IN ('USR_SUPERADMIN', 'USR_DUENO', 'USR_AUDITOR')
 GROUP BY dbusername, action_name, return_code
 ORDER BY usuario, veces DESC;


-- =========================================================================
-- 4. Seguridad de los datos (P2)
-- =========================================================================

-- En reposo: ADB cifra los tablespaces con TDE.
SELECT tablespace_name, encrypted FROM dba_tablespaces ORDER BY tablespace_name;

-- En tránsito: la conexión va por TCPS con el wallet (ya se vio arriba en "protocolo").

-- Contraseñas de la app: solo guardamos el hash bcrypt. Mostramos el prefijo y el largo, nunca el hash.
SELECT 'superadmins' AS tabla, SUBSTR(contrasena_encriptada, 1, 4) AS prefijo,
       LENGTH(contrasena_encriptada) AS largo, COUNT(*) AS filas
  FROM citari.superadmins
 GROUP BY SUBSTR(contrasena_encriptada, 1, 4), LENGTH(contrasena_encriptada)
UNION ALL
SELECT 'duenos_de_dominios', SUBSTR(contrasena_encriptada, 1, 4),
       LENGTH(contrasena_encriptada), COUNT(*)
  FROM citari.duenos_de_dominios
 GROUP BY SUBSTR(contrasena_encriptada, 1, 4), LENGTH(contrasena_encriptada);

-- Cifrado de columna con AES-256. La llave no vive en CITARI sino en CITARI_SEC,
-- y solo CITARI y el rol de superadmin pueden usar el paquete.
SELECT owner, object_name, object_type
  FROM dba_objects
 WHERE owner = 'CITARI_SEC'
 ORDER BY object_type, object_name;

SELECT grantee, privilege
  FROM dba_tab_privs
 WHERE owner = 'CITARI_SEC' AND table_name = 'PKG_CIFRADO'
 ORDER BY grantee;

-- Lo que hay guardado en la tabla: bytes que no se pueden leer...
SELECT cliente_id,
       RAWTOHEX(UTL_RAW.SUBSTR(documento_identidad_cifrado, 1, 16)) || '...' AS guardado
  FROM citari.clientes_datos_sensibles
 ORDER BY cliente_id
 FETCH FIRST 5 ROWS ONLY;

-- ...y lo que devuelve la vista autorizada.
SELECT cliente_id, documento_identidad
  FROM citari.v_clientes_sensibles_descifrado
 ORDER BY cliente_id
 FETCH FIRST 5 ROWS ONLY;

-- Redacción: al auditor le salen los correos y teléfonos tapados (xxxx@email.com, ****3001).
-- Aquí vemos las políticas; el efecto se ve conectándose como USR_AUDITOR (D3-USR_AUDITOR.sql).
SELECT object_name AS tabla, policy_name, expression AS aplica_cuando, enable
  FROM redaction_policies
 WHERE object_owner = 'CITARI';

SELECT object_name AS tabla, column_name AS columna, function_type
  FROM redaction_columns
 WHERE object_owner = 'CITARI';


-- =========================================================================
-- 5. Monitoreo y rendimiento (P3)
-- =========================================================================

-- Quién está conectado.
SELECT username, status, COUNT(*) AS sesiones
  FROM v$session
 WHERE username IS NOT NULL
 GROUP BY username, status
 ORDER BY username, status;

-- Cuánto espacio usa el esquema. Las PERF_ tienen 100.000 filas y aun así pesan poco
-- porque ADB comprime las tablas (QUERY HIGH).
SELECT segment_type, COUNT(*) AS segmentos, ROUND(SUM(bytes) / 1024 / 1024, 2) AS mb
  FROM dba_segments
 WHERE owner = 'CITARI'
 GROUP BY segment_type
 ORDER BY mb DESC;

SELECT table_name, num_rows, blocks, compress_for
  FROM dba_tables
 WHERE owner = 'CITARI'
   AND table_name IN ('RESERVACIONES', 'PERF_RESERVACIONES')
 ORDER BY table_name;

-- La prueba en vivo. Es la consulta del listado de reservas de la API
-- (negocio 7, confirmadas, página de 20) sobre la copia de 100.000 filas.
-- Primero sin el índice y después con él. Fíjense en la columna Buffers del plan.
SET SERVEROUTPUT OFF
COLUMN sql_id_plan NEW_VALUE v_sql_id_plan NOPRINT

-- Sin índice
ALTER INDEX citari.ix_perf_reserv_dom_fecha INVISIBLE;

SELECT /*+ GATHER_PLAN_STATISTICS NO_RESULT_CACHE */ /* defensa_sin_indice */
       v.reserva_id, v.cliente_nombre, v.servicio_nombre, v.localidad_nombre,
       v.fecha_inicio, v.estado, v.dominio_id, v.localidad_id, v.servicio_id,
       v.fecha_final, v.nota_cliente, v.creado_en
  FROM citari.perf_v_detalle_reservaciones v
 WHERE v.dominio_id = 7
   AND v.estado = 'confirmada'
 ORDER BY v.fecha_inicio DESC, v.reserva_id DESC
 OFFSET 0 ROWS FETCH NEXT 20 ROWS ONLY;

SELECT sql_id AS sql_id_plan
  FROM v$sql
 WHERE sql_text LIKE 'SELECT /*+ GATHER_PLAN_STATISTICS NO_RESULT_CACHE */ /* defensa_sin_indice */%'
 ORDER BY last_active_time DESC
 FETCH FIRST 1 ROWS ONLY;

SELECT plan_table_output
  FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR('&v_sql_id_plan', NULL, 'ALLSTATS LAST'));

-- Con índice: (dominio_id, fecha_inicio DESC, reserva_id DESC)
ALTER INDEX citari.ix_perf_reserv_dom_fecha VISIBLE;

SELECT /*+ GATHER_PLAN_STATISTICS NO_RESULT_CACHE */ /* defensa_con_indice */
       v.reserva_id, v.cliente_nombre, v.servicio_nombre, v.localidad_nombre,
       v.fecha_inicio, v.estado, v.dominio_id, v.localidad_id, v.servicio_id,
       v.fecha_final, v.nota_cliente, v.creado_en
  FROM citari.perf_v_detalle_reservaciones v
 WHERE v.dominio_id = 7
   AND v.estado = 'confirmada'
 ORDER BY v.fecha_inicio DESC, v.reserva_id DESC
 OFFSET 0 ROWS FETCH NEXT 20 ROWS ONLY;

SELECT sql_id AS sql_id_plan
  FROM v$sql
 WHERE sql_text LIKE 'SELECT /*+ GATHER_PLAN_STATISTICS NO_RESULT_CACHE */ /* defensa_con_indice */%'
 ORDER BY last_active_time DESC
 FETCH FIRST 1 ROWS ONLY;

SELECT plan_table_output
  FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR('&v_sql_id_plan', NULL, 'ALLSTATS LAST'));

COLUMN sql_id_plan CLEAR
SET SERVEROUTPUT ON

-- Sin índice lee unos 4.000 bloques y ordena todo (WINDOW SORT).
-- Con índice lee unos 66 y ya viene ordenado (WINDOW NOSORT STOPKEY).

-- Las consultas de la app que más leen, para saber dónde mirar después.
SELECT sql_id, executions AS ejecuciones, buffer_gets AS lecturas,
       ROUND(elapsed_time / 1000) AS ms_total,
       SUBSTR(sql_text, 1, 70) AS consulta
  FROM v$sql
 WHERE parsing_schema_name = 'CITARI'
 ORDER BY buffer_gets DESC
 FETCH FIRST 10 ROWS ONLY;


-- =========================================================================
-- 6. Vistas materializadas (P4)
-- =========================================================================

-- Dos reportes precalculados que se refrescan a pedido.
SELECT mview_name, refresh_mode, refresh_method,
       TO_CHAR(last_refresh_date, 'YYYY-MM-DD HH24:MI') AS ultimo_refresco,
       staleness
  FROM dba_mviews
 WHERE owner = 'CITARI'
 ORDER BY mview_name;

SELECT dominio, estado, TO_CHAR(mes, 'YYYY-MM') AS mes, total_reservas
  FROM citari.mv_reservas_dominio_estado_mes
 ORDER BY dominio, mes
 FETCH FIRST 10 ROWS ONLY;

-- Mismo reporte sacado de las tablas (joins + group by) contra leerlo de la vista.
EXPLAIN PLAN SET STATEMENT_ID = 'directo' FOR
SELECT r.dominio_id, d.nombre, e.nombre, TRUNC(r.fecha_inicio, 'MM'), COUNT(*)
  FROM citari.reservaciones r
  JOIN citari.dominios d              ON d.dominio_id = r.dominio_id
  JOIN citari.estados_reservaciones e ON e.estado_reservacion_id = r.estado_reservacion_id
 GROUP BY r.dominio_id, d.nombre, e.nombre, TRUNC(r.fecha_inicio, 'MM');

SELECT plan_table_output FROM TABLE(DBMS_XPLAN.DISPLAY(NULL, 'directo', 'BASIC +COST'));

EXPLAIN PLAN SET STATEMENT_ID = 'con_mv' FOR
SELECT dominio_id, dominio, estado, mes, total_reservas
  FROM citari.mv_reservas_dominio_estado_mes;

SELECT plan_table_output FROM TABLE(DBMS_XPLAN.DISPLAY(NULL, 'con_mv', 'BASIC +COST'));

-- Y que den lo mismo: la diferencia en los dos sentidos tiene que ser 0.
SELECT COUNT(*) AS filas_distintas
  FROM ((SELECT r.dominio_id, e.nombre AS estado, TRUNC(r.fecha_inicio, 'MM') AS mes, COUNT(*) AS total_reservas
           FROM citari.reservaciones r
           JOIN citari.estados_reservaciones e ON e.estado_reservacion_id = r.estado_reservacion_id
          GROUP BY r.dominio_id, e.nombre, TRUNC(r.fecha_inicio, 'MM')
         MINUS
         SELECT dominio_id, estado, mes, total_reservas FROM citari.mv_reservas_dominio_estado_mes)
        UNION ALL
        (SELECT dominio_id, estado, mes, total_reservas FROM citari.mv_reservas_dominio_estado_mes
         MINUS
         SELECT r.dominio_id, e.nombre, TRUNC(r.fecha_inicio, 'MM'), COUNT(*)
           FROM citari.reservaciones r
           JOIN citari.estados_reservaciones e ON e.estado_reservacion_id = r.estado_reservacion_id
          GROUP BY r.dominio_id, e.nombre, TRUNC(r.fecha_inicio, 'MM')));


-- =========================================================================
-- 7. Respaldo y recuperación (P4)
-- =========================================================================

-- Los respaldos automáticos de ADB se muestran en la consola de OCI.
-- Aquí va el respaldo lógico: el export de Data Pump, cifrado.
SELECT object_name AS archivo,
       ROUND(bytes / 1024 / 1024, 2) AS mb,
       TO_CHAR(last_modified, 'YYYY-MM-DD HH24:MI') AS fecha
  FROM DBMS_CLOUD.LIST_FILES('DATA_PUMP_DIR')
 ORDER BY last_modified DESC;

-- Ese respaldo lo importamos en CITARI_RESTORE. Si la restauración sirve,
-- cada tabla tiene las mismas filas que la original.
DECLARE
  v_original   NUMBER;
  v_restaurada NUMBER;
  v_tot_orig   NUMBER := 0;
  v_tot_rest   NUMBER := 0;
  v_distintas  NUMBER := 0;
BEGIN
  DBMS_OUTPUT.PUT_LINE(RPAD('TABLA', 34) || LPAD('CITARI', 8) || LPAD('RESTORE', 9));
  FOR t IN (SELECT table_name
              FROM dba_tables
             WHERE owner = 'CITARI'
               AND table_name NOT LIKE 'PERF\_%' ESCAPE '\'
               AND table_name NOT LIKE 'BIN$%'
               AND table_name <> 'CLIENTES_DATOS_SENSIBLES'
               AND table_name NOT IN (SELECT mview_name FROM dba_mviews WHERE owner = 'CITARI')
             ORDER BY table_name)
  LOOP
    EXECUTE IMMEDIATE 'SELECT COUNT(*) FROM citari."' || t.table_name || '"' INTO v_original;
    BEGIN
      EXECUTE IMMEDIATE 'SELECT COUNT(*) FROM citari_restore."' || t.table_name || '"' INTO v_restaurada;
    EXCEPTION
      WHEN OTHERS THEN v_restaurada := -1;  -- no se restauró esa tabla
    END;
    v_tot_orig := v_tot_orig + v_original;
    v_tot_rest := v_tot_rest + v_restaurada;
    IF v_original <> v_restaurada THEN
      v_distintas := v_distintas + 1;
    END IF;
    DBMS_OUTPUT.PUT_LINE(RPAD(t.table_name, 34) || LPAD(v_original, 8) || LPAD(v_restaurada, 9));
  END LOOP;
  DBMS_OUTPUT.PUT_LINE(RPAD('TOTAL', 34) || LPAD(v_tot_orig, 8) || LPAD(v_tot_rest, 9));
  DBMS_OUTPUT.PUT_LINE('Tablas que no coinciden: ' || v_distintas);
END;
/

-- La copia restaurada queda bloqueada: es evidencia, no un sistema en uso.
SELECT username, account_status FROM dba_users WHERE username = 'CITARI_RESTORE';

-- Fin.
