-- 043-resumen: subscript de 043-medicion-admin.sql. Recibe la etiqueta (&1), que va como literal en la lista del SELECT para ubicar el cursor y muestra promedios de V$SQL y el plan real del ultimo cursor.
COLUMN sql_id NEW_VALUE v_sqlid NOPRINT
COLUMN child_number NEW_VALUE v_child NOPRINT
SELECT sql_id, child_number FROM (
  SELECT sql_id, child_number FROM v$sql
  WHERE  sql_text LIKE '%''&1''%' AND sql_text NOT LIKE '%v$sql%' AND sql_text NOT LIKE 'DECLARE%' AND parsing_schema_name = 'ADMIN'
  ORDER  BY last_active_time DESC) WHERE ROWNUM = 1;
SELECT '&1' AS variante, executions AS ejec, ROUND(buffer_gets/executions) AS lecturas_logicas_por_ejec,
       ROUND(elapsed_time/executions/1000, 2) AS ms_por_ejec, ROUND(cpu_time/executions/1000, 2) AS cpu_ms_por_ejec,
       rows_processed/executions AS filas, plan_hash_value
FROM   v$sql WHERE sql_id = '&v_sqlid' AND child_number = &v_child;
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR('&v_sqlid', &v_child, 'ALLSTATS LAST -PROJECTION -ALIAS'));
