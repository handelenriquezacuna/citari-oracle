-- 041: consultas de monitoreo (disponibilidad, desempeno y capacidad) sobre ADB citarioracle.
-- Lo ejecuta ADMIN (necesita V$ y DBA_*). Orden: independiente; corre despues de 00-admin y antes/despues de 042.
-- Solo lectura: no crea ni modifica objetos. Re-ejecutable.
SET PAGESIZE 100
SET LINESIZE 200
SET FEEDBACK ON
SET SQLBLANKLINES ON
COLUMN banner FORMAT A80
COLUMN sql_text FORMAT A60 TRUNCATED
COLUMN event FORMAT A45
COLUMN wait_class FORMAT A16
COLUMN segment_name FORMAT A38
COLUMN username FORMAT A18
COLUMN machine FORMAT A28
COLUMN program FORMAT A28
COLUMN action_name FORMAT A22
COLUMN os_username FORMAT A14
COLUMN return_code FORMAT 99999
COLUMN profile FORMAT A22
COLUMN resource_name FORMAT A24
COLUMN limit FORMAT A12
COLUMN tablespace_name FORMAT A12

PROMPT === DISPONIBILIDAD =====================================================
PROMPT -- D1. Version y estado de la instancia y del servicio
SELECT banner FROM v$version;
SELECT instance_name, status, database_status, logins, TO_CHAR(startup_time,'YYYY-MM-DD HH24:MI') AS inicio
FROM   v$instance;
SELECT name, open_mode, cdb FROM v$database;
-- Se recorta el prefijo del identificador de la base (propio de la tenencia) para no publicarlo.
SELECT SUBSTR(sys_context('USERENV','SERVICE_NAME'), INSTR(sys_context('USERENV','SERVICE_NAME'),'_')+1) AS servicio,
       SUBSTR(sys_context('USERENV','CON_NAME'),     INSTR(sys_context('USERENV','CON_NAME'),'_')+1)     AS pdb
FROM   dual;

PROMPT -- D2. Sesiones por usuario y estado (activas e inactivas)
SELECT username, status, COUNT(*) AS sesiones
FROM   v$session
WHERE  type = 'USER'
GROUP  BY username, status
ORDER  BY sesiones DESC;

PROMPT -- D3. Sesiones activas ahora (excluye la propia)
SELECT sid, username, status, machine, program, sql_id, ROUND(last_call_et) AS seg_en_estado
FROM   v$session
WHERE  type = 'USER' AND status = 'ACTIVE' AND sid <> sys_context('USERENV','SID')
ORDER  BY last_call_et DESC;

PROMPT -- D4. Logins fallidos recientes (UNIFIED_AUDIT_TRAIL, ultimos 7 dias; return_code <> 0)
SELECT TO_CHAR(event_timestamp,'YYYY-MM-DD HH24:MI:SS') AS cuando, dbusername AS username,
       action_name, return_code
FROM   unified_audit_trail
WHERE  action_name = 'LOGON' AND return_code <> 0
  AND  event_timestamp > SYSTIMESTAMP - INTERVAL '7' DAY
ORDER  BY event_timestamp DESC
FETCH FIRST 15 ROWS ONLY;

PROMPT -- D5. Resumen de logins en 7 dias: exitosos vs fallidos por usuario
SELECT dbusername AS username,
       SUM(CASE WHEN return_code = 0 THEN 1 ELSE 0 END)  AS exitosos,
       SUM(CASE WHEN return_code <> 0 THEN 1 ELSE 0 END) AS fallidos
FROM   unified_audit_trail
WHERE  action_name = 'LOGON'
  AND  event_timestamp > SYSTIMESTAMP - INTERVAL '7' DAY
GROUP  BY dbusername
ORDER  BY fallidos DESC, exitosos DESC
FETCH FIRST 15 ROWS ONLY;

PROMPT -- D6. Cuentas bloqueadas o vencidas
SELECT username, account_status, TO_CHAR(lock_date,'YYYY-MM-DD HH24:MI') AS bloqueada_en
FROM   dba_users
WHERE  account_status <> 'OPEN' AND oracle_maintained = 'N'
ORDER  BY username;

PROMPT === DESEMPENO ==========================================================
PROMPT -- P1. Top SQL de CITARI por lecturas logicas (buffer_gets)
SELECT sql_id, executions AS ejec, ROUND(elapsed_time/1000) AS ms_total,
       ROUND(elapsed_time/1000/NULLIF(executions,0),2) AS ms_por_ejec,
       buffer_gets, disk_reads, rows_processed AS filas, sql_text
FROM   v$sql
WHERE  parsing_schema_name = 'CITARI' AND sql_text NOT LIKE '%v$sql%' AND sql_text NOT LIKE '%V$SQL%'
ORDER  BY buffer_gets DESC
FETCH FIRST 10 ROWS ONLY;

PROMPT -- P2. Top SQL de CITARI por tiempo transcurrido
SELECT sql_id, executions AS ejec, ROUND(elapsed_time/1000) AS ms_total,
       ROUND(cpu_time/1000) AS ms_cpu, buffer_gets, sql_text
FROM   v$sql
WHERE  parsing_schema_name = 'CITARI' AND sql_text NOT LIKE '%v$sql%' AND sql_text NOT LIKE '%V$SQL%'
ORDER  BY elapsed_time DESC
FETCH FIRST 10 ROWS ONLY;

PROMPT -- P3. Esperas acumuladas por clase (sin Idle), desde el arranque de la instancia
SELECT wait_class, ROUND(SUM(time_waited_micro)/1e6,1) AS seg_espera, SUM(total_waits) AS esperas
FROM   v$system_event
WHERE  wait_class <> 'Idle'
GROUP  BY wait_class
ORDER  BY seg_espera DESC;

PROMPT -- P4. Los 10 eventos de espera mas costosos (sin Idle)
SELECT event, wait_class, total_waits, ROUND(time_waited_micro/1e6,2) AS seg_espera,
       ROUND(average_wait_fg,2) AS cs_promedio_fg
FROM   v$system_event
WHERE  wait_class <> 'Idle'
ORDER  BY time_waited_micro DESC
FETCH FIRST 10 ROWS ONLY;

PROMPT -- P5. Esperas actuales de sesiones de usuario
SELECT username, event, wait_class, state, ROUND(seconds_in_wait) AS seg
FROM   v$session
WHERE  type = 'USER' AND wait_class <> 'Idle'
ORDER  BY seconds_in_wait DESC;

PROMPT -- P6. Metricas de sistema (CPU y E/S). En ADB V$SYSMETRIC devuelve 0 filas en el PDB; la alternativa es V$CON_SYSMETRIC
SELECT metric_name, ROUND(value,2) AS valor, metric_unit
FROM   v$con_sysmetric
WHERE  metric_name IN ('CPU Usage Per Sec','Database CPU Time Ratio','Average Active Sessions',
                       'Logical Reads Per Sec','Physical Reads Per Sec','Executions Per Sec')
ORDER  BY metric_name;

PROMPT -- P7. Tiempo de base de datos acumulado: DB time frente a DB CPU
SELECT stat_name, ROUND(value/1e6,1) AS segundos
FROM   v$sys_time_model
WHERE  stat_name IN ('DB time','DB CPU');

PROMPT === CAPACIDAD ==========================================================
PROMPT -- C1. Almacenamiento del tablespace de datos (bloques de 8 KB)
SELECT tablespace_name,
       ROUND(used_space*block_size/1024/1024,1)       AS usado_mb,
       ROUND(tablespace_size*block_size/1024/1024/1024,1) AS maximo_gb,
       ROUND(used_percent,4)                          AS pct_usado
FROM   dba_tablespace_usage_metrics
ORDER  BY used_space*block_size DESC;

PROMPT -- C2. Espacio del esquema CITARI por tipo de segmento
SELECT segment_type, COUNT(*) AS segmentos, ROUND(SUM(bytes)/1024/1024,2) AS mb
FROM   dba_segments
WHERE  owner = 'CITARI'
GROUP  BY segment_type
ORDER  BY SUM(bytes) DESC;

PROMPT -- C3. Mayores segmentos de CITARI (tablas e indices)
SELECT segment_name, segment_type, ROUND(bytes/1024/1024,2) AS mb, blocks
FROM   dba_segments
WHERE  owner = 'CITARI'
ORDER  BY bytes DESC
FETCH FIRST 15 ROWS ONLY;

PROMPT -- C4. Filas estimadas por tabla de CITARI (estadisticas) y su tamano
SELECT t.table_name, t.num_rows, ROUND(NVL(s.bytes,0)/1024,0) AS kb_tabla
FROM   dba_tables t
LEFT   JOIN dba_segments s ON s.owner = t.owner AND s.segment_name = t.table_name AND s.segment_type = 'TABLE'
WHERE  t.owner = 'CITARI' AND t.table_name NOT LIKE 'PERF\_%' ESCAPE '\'
ORDER  BY t.num_rows DESC NULLS LAST
FETCH FIRST 10 ROWS ONLY;

PROMPT -- C5. Sesiones simultaneas contra el limite de la instancia
SELECT (SELECT COUNT(*) FROM v$session WHERE type = 'USER') AS sesiones_usuario,
       (SELECT TO_NUMBER(value) FROM v$parameter WHERE name = 'sessions') AS max_sessions,
       ROUND(100*(SELECT COUNT(*) FROM v$session)/(SELECT TO_NUMBER(value) FROM v$parameter WHERE name = 'sessions'),1) AS pct_uso_total
FROM   dual;

PROMPT -- C6. Perfil asignado a cada usuario de la app y sus limites de sesion/intentos
SELECT u.username, u.profile, p.resource_name, p.limit
FROM   dba_users u
JOIN   dba_profiles p ON p.profile = u.profile
WHERE  (u.username = 'CITARI' OR u.username LIKE 'USR\_%' ESCAPE '\')
  AND  p.resource_name IN ('SESSIONS_PER_USER','IDLE_TIME','CONNECT_TIME','FAILED_LOGIN_ATTEMPTS','PASSWORD_LIFE_TIME')
ORDER  BY u.username, p.resource_name;

PROMPT -- C7. Sesiones actuales por usuario frente a SESSIONS_PER_USER de su perfil
SELECT u.username, u.profile,
       (SELECT p.limit FROM dba_profiles p WHERE p.profile = u.profile AND p.resource_name = 'SESSIONS_PER_USER') AS limite,
       (SELECT COUNT(*) FROM v$session s WHERE s.username = u.username) AS sesiones_ahora
FROM   dba_users u
WHERE  u.username = 'CITARI' OR u.username LIKE 'USR\_%' ESCAPE '\'
ORDER  BY u.username;
