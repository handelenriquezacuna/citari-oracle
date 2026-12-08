# Evidencias P3: monitoreo y optimización

Fecha de ejecución: 2026-12-07. Base: Autonomous Database (ATP) `citarioracle`, servicio `tp`, Oracle AI Database 26ai (23.26.4.1). Todas las salidas son reales, ejecutadas con `make adb-sql`. Los identificadores propios de la tenencia (prefijo del servicio y de la PDB) se recortan en la propia consulta.

Comandos ejecutados, en este orden:

```
make adb-sql AS=ADMIN  FILE=04-monitoreo/041-consultas-monitoreo.sql   # secciones 1 a 3
make adb-sql AS=CITARI FILE=04-monitoreo/042-optimizacion.sql          # sección 4: copias PERF_, mejoras, planes estimados
make adb-sql AS=ADMIN  FILE=04-monitoreo/043-medicion-admin.sql        # sección 5: medición real antes/después
```

Resultado: los tres terminaron sin ORA-. Tras ejecutarlos, `curl localhost:8001/ready` devolvió `{"status":"ok"}` y `/api/v1/public/salon-linda/services` devolvió 200.

## Hallazgos de accesos en ADB

| Vista o recurso | Resultado | Alternativa usada |
|---|---|---|
| `V$SYSMETRIC` como ADMIN | Accesible, pero devuelve 0 filas en el PDB | `V$CON_SYSMETRIC` (149 filas) |
| `UNIFIED_AUDIT_TRAIL`, `DBA_SEGMENTS`, `DBA_PROFILES`, `V$SQL`, `V$SESSION`, `V$SYSTEM_EVENT` como ADMIN | Accesibles | ninguna |
| `V$SQL`, `V$SESSION`, `V$MYSTAT`, `V$SQL_PLAN_STATISTICS_ALL` como CITARI | `User has no SELECT privilege on V$SQL` (SQLcl, `SET AUTOTRACE` y `DISPLAY_CURSOR` no funcionan) | La medición real se ejecuta como ADMIN sobre `CITARI.PERF_*` (script 043). No se otorgaron privilegios nuevos a CITARI para no ampliar los de la cuenta de la aplicación. |
| Enterprise Manager clásico | No existe en ADB | Performance Hub y Database Actions (pendiente confirmar con el profesor) |

## 1 a 3. 041-consultas-monitoreo.sql (ADMIN)

```
=== DISPONIBILIDAD =====================================================
-- D1. Version y estado de la instancia y del servicio

BANNER
______________________________________________________________________________
Oracle AI Database 26ai Enterprise Edition Release 23.26.4.1.0 - Production

1 row selected.

INSTANCE_NAME    STATUS    DATABASE_STATUS    LOGINS     INICIO
________________ _________ __________________ __________ ___________________
eqm1pod2         OPEN      ACTIVE             ALLOWED    2026-12-06 10:46

1 row selected.

NAME       OPEN_MODE     CDB
__________ _____________ ______
EQM1POD    READ WRITE    YES

1 row selected.

SERVICIO                               PDB
______________________________________ _______________
<servicio>_tp.adb.oraclecloud.com    CITARIORACLE

1 row selected.

-- D2. Sesiones por usuario y estado (activas e inactivas)

USERNAME    STATUS         SESIONES
___________ ___________ ___________
ADMIN       ACTIVE                2
CITARI      INACTIVE              2

2 rows selected.

-- D3. Sesiones activas ahora (excluye la propia)

     SID USERNAME    STATUS    MACHINE         PROGRAM    SQL_ID              SEG_EN_ESTADO
________ ___________ _________ _______________ __________ ________________ ________________
   30497 ADMIN       ACTIVE    e1ba92f91db2    SQLcl      0kch4nja17u6x                   0

1 row selected.

-- D4. Logins fallidos recientes (UNIFIED_AUDIT_TRAIL, ultimos 7 dias; return_code <> 0)

CUANDO                 USERNAME    ACTION_NAME       RETURN_CODE
______________________ ___________ ______________ ______________
2026-12-08 03:47:42    CITARI      LOGON                    1017
2026-12-08 03:39:50    ADMIN       LOGON                    1017
2026-12-08 03:39:47    CITARI      LOGON                    1017
2026-12-08 03:36:43    SONDEO      LOGON                    1017

4 rows selected.

-- D5. Resumen de logins en 7 dias: exitosos vs fallidos por usuario

USERNAME       EXITOSOS    FALLIDOS
___________ ___________ ___________
CITARI                0           2
SONDEO                0           1
ADMIN                 0           1
SYS                   1           0

4 rows selected.

-- D6. Cuentas bloqueadas o vencidas

USERNAME         ACCOUNT_STATUS    BLOQUEADA_EN
________________ _________________ ___________________
ADBSNMP          LOCKED            2024-04-16 04:06
ADB_APP_STORE    LOCKED            2024-04-16 04:06
DCAT_ADMIN       LOCKED            2024-04-16 04:06
GGADMIN          LOCKED            2024-04-16 04:06
RMAN$CATALOG     LOCKED            2025-01-17 09:10

5 rows selected.

=== DESEMPENO ==========================================================
-- P1. Top SQL de CITARI por lecturas logicas (buffer_gets)

SQL_ID               EJEC    MS_TOTAL    MS_POR_EJEC    BUFFER_GETS    DISK_READS    FILAS SQL_TEXT
________________ ________ ___________ ______________ ______________ _____________ ________ _____________________________________________________________________________________________________________
7xd5x3tnsyqbf           1        1527        1526.83         360039             0        1 DECLARE   t0 NUMBER; n NUMBER; i PLS_INTEGER;   N_ITER CONSTANT PLS_INTEGER := 20000;   t_dir1 NUMBER; t_mv1 
bhzysvarn8jjf       20000         786           0.04         240006             0    20000 SELECT /*+ NO_RESULT_CACHE */ SUM(C) FROM ( SELECT COUNT(*) C FROM RESERVACIONES R JOIN DOMINIOS D ON D.DOMIN
39v4mypa3tkpq          78         836          10.72         159885             4       78 select count(1) cnt from all_errors where owner = :SCHEMA_CONTEXT
8zyd6cps4pwht           3        3129        1042.86         111727           751        3 BEGIN   FOR t IN (SELECT column_value AS n FROM TABLE(sys.odcivarchar2list(     'REGISTROS',     'CODIGOS_DE_
9j60n5m8ztpb9       20000         153           0.01          60007             0    20000 SELECT /*+ NO_RESULT_CACHE */ SUM(TOTAL_RESERVAS) FROM ( SELECT COUNT(R.RESERVA_ID) TOTAL_RESERVAS FROM SERVI
04wfz39z3zu8y       20000         297           0.01          40012             0    20000 SELECT /*+ NO_RESULT_CACHE */ SUM(TOTAL_RESERVAS) FROM MV_RESERVAS_DOMINIO_ESTADO_MES WHERE DOMINIO_ID = 1
9ta5w0mpqptxr           1         166         166.18          36045             0        1 DECLARE   t0 NUMBER; n NUMBER; i PLS_INTEGER;   N_ITER CONSTANT PLS_INTEGER := 2000;   t_dir1 NUMBER; t_mv1 N
9d87hvsju1v65           5        1820         364.05          21983            21        5 DECLARE   n NUMBER;   fuera NUMBER := 0; BEGIN   FOR t IN (SELECT table_name FROM user_tables ORDER BY table_
6draz9fs3361z       20000          48              0          20014             0    20000 SELECT /*+ NO_RESULT_CACHE */ SUM(TOTAL_RESERVAS) FROM ( SELECT TOTAL_RESERVAS FROM MV_SERVICIOS_MAS_RESERVAD
34pnr0qk1dpkj         267        8746          32.76          15494            38      107 BEGIN sp_crear_reservacion(p_dominio_id => :dominio_id, p_servicio_id => :servicio_id, p_localidad_id => :loc

10 rows selected.

-- P2. Top SQL de CITARI por tiempo transcurrido

SQL_ID               EJEC    MS_TOTAL    MS_CPU    BUFFER_GETS SQL_TEXT
________________ ________ ___________ _________ ______________ _________________________________________________________________________________________________________________________________________
34pnr0qk1dpkj         267        8746       483          15494 BEGIN sp_crear_reservacion(p_dominio_id => :dominio_id, p_servicio_id => :servicio_id, p_localidad_id => :localidad_id, p_bloque_disponib
8zyd6cps4pwht           3        3129      1581         111727 BEGIN   FOR t IN (SELECT column_value AS n FROM TABLE(sys.odcivarchar2list(     'REGISTROS',     'CODIGOS_DE_RASTREOS',     'RESERVACIONE
9d87hvsju1v65           5        1820      1780          21983 DECLARE   n NUMBER;   fuera NUMBER := 0; BEGIN   FOR t IN (SELECT table_name FROM user_tables ORDER BY table_name) LOOP     EXECUTE IMMED
7xd5x3tnsyqbf           1        1527      1527         360039 DECLARE   t0 NUMBER; n NUMBER; i PLS_INTEGER;   N_ITER CONSTANT PLS_INTEGER := 20000;   t_dir1 NUMBER; t_mv1 NUMBER; t_dir2 NUMBER; t_mv2
39v4mypa3tkpq          78         836       801         159885 select count(1) cnt from all_errors where owner = :SCHEMA_CONTEXT
bhzysvarn8jjf       20000         786       786         240006 SELECT /*+ NO_RESULT_CACHE */ SUM(C) FROM ( SELECT COUNT(*) C FROM RESERVACIONES R JOIN DOMINIOS D ON D.DOMINIO_ID=R.DOMINIO_ID JOIN ESTA
6d70xtcjkamfq          78         650       193           5166 BEGIN sp_crear_cliente(p_dominio_id => :dominio_id, p_nombre => :nombre, p_apellido_1 => :apellido_1, p_apellido_2 => :apellido_2, p_corr
guwdpb6c4q7cq          16         608        10            150 SELECT bloque_id AS bloque_disponibilidad_id, fecha_de_bloque AS fecha_bloque, fecha_inicio AS fecha_inicio, fecha_final AS fecha_final, 
71vcf2gxvt4jr           3         379       245           9389 BEGIN   FOR v IN (SELECT 'MV_RESERVAS_DOMINIO_ESTADO_MES' n FROM dual UNION ALL SELECT 'MV_SERVICIOS_MAS_RESERVADOS' FROM dual) LOOP     
cvd08cnbhs0ds           1         327       114           3490 SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(NULL,'directa','BASIC +COST'))

10 rows selected.

-- P3. Esperas acumuladas por clase (sin Idle), desde el arranque de la instancia

WAIT_CLASS           SEG_ESPERA    ESPERAS
_________________ _____________ __________
Application                37.5       2005
User I/O                   36.4      69206
Other                      14.7     135609
System I/O                  1.8      18027
Cluster                     0.9      13382
Concurrency                 0.4       1448
Commit                      0.2       1276
Configuration                 0         85
Administrative                0          1
Network                       0      22156

10 rows selected.

-- P4. Los 10 eventos de espera mas costosos (sin Idle)

EVENT                                           WAIT_CLASS        TOTAL_WAITS    SEG_ESPERA    CS_PROMEDIO_FG
_______________________________________________ ______________ ______________ _____________ _________________
SQL*Net break/reset to client                   Application               526         24.25              4.61
cell single block physical read                 User I/O                 1864         11.56              0.61
enq: TX - row lock contention                   Application               150          8.17              5.45
cell single block physical read: flash cache    User I/O                20734          7.91              0.03
cell multiblock physical read                   User I/O                 2228          5.25              0.25
enq: RC - Result Cache: Contention              Application                69          4.66              6.75
Failed Logon Delay                              Other                       4             4            100.01
reliable message                                Other                    6924          3.91              0.06
direct path read                                User I/O                 2109          3.62              0.17
cell list of blocks physical read               User I/O                 6792          2.51              0.04

10 rows selected.

-- P5. Esperas actuales de sesiones de usuario

0 rows selected.

-- P6. Metricas de sistema (CPU y E/S). En ADB V$SYSMETRIC devuelve 0 filas en el PDB; la alternativa es V$CON_SYSMETRIC

METRIC_NAME                      VALOR METRIC_UNIT
__________________________ ___________ __________________________
Average Active Sessions           0.23 Active Sessions
CPU Usage Per Sec                19.15 CentiSeconds Per Second
Database CPU Time Ratio          82.16 % Cpu/DB_Time
Executions Per Sec             2481.55 Executes Per Second
Logical Reads Per Sec         16446.56 Reads Per Second
Physical Reads Per Sec           19.21 Reads Per Second

6 rows selected.

-- P7. Tiempo de base de datos acumulado: DB time frente a DB CPU

STAT_NAME       SEGUNDOS
____________ ___________
DB time            229.8
DB CPU             148.1

2 rows selected.

=== CAPACIDAD ==========================================================
-- C1. Almacenamiento del tablespace de datos (bloques de 8 KB)

TABLESPACE_NAME       USADO_MB    MAXIMO_GB    PCT_USADO
__________________ ___________ ____________ ____________
SYSAUX                  1675.3       1121.5       0.1459
SYSTEM                  1394.1       1120.3       0.1215
DATA                     274.9         1120        0.024
UNDO_8                      89         51.2       0.1698
DBFS_DATA                  7.3         1119       0.0006
TEMP                         0        307.2            0

6 rows selected.

-- C2. Espacio del esquema CITARI por tipo de segmento

SEGMENT_TYPE       SEGMENTOS      MB
_______________ ____________ _______
INDEX                     64       4
TABLE                     27    1.69
LOBSEGMENT                 4       1
LOBINDEX                   4    0.25

4 rows selected.

-- C3. Mayores segmentos de CITARI (tablas e indices)

SEGMENT_NAME                                 SEGMENT_TYPE         MB    BLOCKS
____________________________________________ _______________ _______ _________
SYS_LOB0000158565C00006$$                    LOBSEGMENT         0.25        32
SYS_LOB0000158649C00009$$                    LOBSEGMENT         0.25        32
SYS_LOB0000158649C00008$$                    LOBSEGMENT         0.25        32
SYS_LOB0000158609C00005$$                    LOBSEGMENT         0.25        32
IX_LOCALIDADES_DIRECCION_ID                  INDEX              0.06         8
PK_LOCALIDADES_TELEFONOS                     INDEX              0.06         8
HORARIOS                                     TABLE              0.06         8
IX_HORARIOS_LOCALIDAD_ID                     INDEX              0.06         8
IX_HORARIOS_DOMINIO_ID                       INDEX              0.06         8
PK_HORARIOS                                  INDEX              0.06         8
BLOQUES_DE_DISPONIBILIDAD                    TABLE              0.06         8
IX_BLOQUES_DE_DISPONIBILIDAD_LOCALIDAD_ID    INDEX              0.06         8
IX_BLOQUES_DE_DISPONIBILIDAD_DOMINIO_ID      INDEX              0.06         8
PK_BLOQUES_DE_DISPONIBILIDAD                 INDEX              0.06         8
RESERVACIONES                                TABLE              0.06         8

15 rows selected.

-- C4. Filas estimadas por tabla de CITARI (estadisticas) y su tamano

TABLE_NAME                           NUM_ROWS    KB_TABLA
_________________________________ ___________ ___________
BLOQUES_DE_DISPONIBILIDAD                 150          64
CODIGOS_DE_RASTREOS                       150          64
MV_RESERVAS_DOMINIO_ESTADO_MES            150          64
RESERVACIONES                             150          64
LOCALIDADES_TELEFONOS                      50          64
ESTADOS_DOMINIOS                           50          64
ESTADOS_RESERVACIONES                      50          64
SUPERADMINS                                50          64
SUPERADMINS_CORREOS                        50          64
DOMINIOS                                   50          64

10 rows selected.

-- C5. Sesiones simultaneas contra el limite de la instancia

   SESIONES_USUARIO    MAX_SESSIONS    PCT_USO_TOTAL
___________________ _______________ ________________
                  4             150              2.7

1 row selected.

-- C6. Perfil asignado a cada usuario de la app y sus limites de sesion/intentos

USERNAME          PROFILE                  RESOURCE_NAME            LIMIT
_________________ ________________________ ________________________ ____________
CITARI            DEFAULT                  CONNECT_TIME             UNLIMITED
CITARI            DEFAULT                  FAILED_LOGIN_ATTEMPTS    10
CITARI            DEFAULT                  IDLE_TIME                UNLIMITED
CITARI            DEFAULT                  PASSWORD_LIFE_TIME       360
CITARI            DEFAULT                  SESSIONS_PER_USER        UNLIMITED
USR_AUDITOR       PERFIL_ADMINISTRATIVO    CONNECT_TIME             DEFAULT
USR_AUDITOR       PERFIL_ADMINISTRATIVO    FAILED_LOGIN_ATTEMPTS    3
USR_AUDITOR       PERFIL_ADMINISTRATIVO    IDLE_TIME                15
USR_AUDITOR       PERFIL_ADMINISTRATIVO    PASSWORD_LIFE_TIME       60
USR_AUDITOR       PERFIL_ADMINISTRATIVO    SESSIONS_PER_USER        1
USR_DUENO         PERFIL_OPERATIVO         CONNECT_TIME             DEFAULT
USR_DUENO         PERFIL_OPERATIVO         FAILED_LOGIN_ATTEMPTS    3
USR_DUENO         PERFIL_OPERATIVO         IDLE_TIME                30
USR_DUENO         PERFIL_OPERATIVO         PASSWORD_LIFE_TIME       90
USR_DUENO         PERFIL_OPERATIVO         SESSIONS_PER_USER        2
USR_SUPERADMIN    PERFIL_ADMINISTRATIVO    CONNECT_TIME             DEFAULT
USR_SUPERADMIN    PERFIL_ADMINISTRATIVO    FAILED_LOGIN_ATTEMPTS    3
USR_SUPERADMIN    PERFIL_ADMINISTRATIVO    IDLE_TIME                15
USR_SUPERADMIN    PERFIL_ADMINISTRATIVO    PASSWORD_LIFE_TIME       60
USR_SUPERADMIN    PERFIL_ADMINISTRATIVO    SESSIONS_PER_USER        1

20 rows selected.

-- C7. Sesiones actuales por usuario frente a SESSIONS_PER_USER de su perfil

USERNAME          PROFILE                  LIMITE          SESIONES_AHORA
_________________ ________________________ ____________ _________________
CITARI            DEFAULT                  UNLIMITED                    2
USR_AUDITOR       PERFIL_ADMINISTRATIVO    1                            0
USR_DUENO         PERFIL_OPERATIVO         2                            0
USR_SUPERADMIN    PERFIL_ADMINISTRATIVO    1                            0

4 rows selected.

```

## 4. 042-optimizacion.sql (CITARI): copias con volumen, planes estimados antes y después

```
=== 0. Limpieza de ejecuciones previas (solo objetos PERF_*)

PL/SQL procedure successfully completed.

=== 1. Copias con volumen, generadas con CONNECT BY a partir de dominios, localidades, clientes, servicios reales

Table PERF_BLOQUES created.

Table PERF_RESERVACIONES created.

Table PERF_BLOQUES altered.

Table PERF_RESERVACIONES altered.

=== 1b. Indices base: los mismos que tienen las tablas reales (PK y FK), para no medir contra una copia sin indices

Index IX_PERF_BLOQUES_DOMINIO_ID created.

Index IX_PERF_BLOQUES_LOCALIDAD_ID created.

Index IX_PERF_RESERV_DOMINIO_ID created.

Index IX_PERF_RESERV_CLIENTE_ID created.

Index IX_PERF_RESERV_SERVICIO_ID created.

Index IX_PERF_RESERV_LOCALIDAD_ID created.

Index IX_PERF_RESERV_ESTADO_ID created.

INDEX UX_PERF_RESERV_BLOQUE created.

PL/SQL procedure successfully completed.

=== 1c. Vistas PERF_ identicas a las reales, apuntando a las copias (se omiten codigo_rastreo y nota_interna: el LEFT JOIN a codigos_de_rastreos no cambia el acceso a reservaciones)

View PERF_V_ESTADO_DISPONIBILIDAD created.

View PERF_V_DETALLE_RESERVACIONES created.

=== 1d. Volumen y distribucion de las copias

TABLA                     FILAS    DOMINIOS
_____________________ _________ ___________
PERF_BLOQUES             100000          50
PERF_RESERVACIONES       100000          50

2 rows selected.

   ESTADO    FILAS
_________ ________
        1    20000
        2    20000
        3    20000
        4    20000
        5    20000

5 rows selected.

=== 2. Indices existentes (reales) de las tablas de origen, para no duplicar

INDEX_NAME                                   COLUMNAS
____________________________________________ ___________________________
IX_BLOQUES_DE_DISPONIBILIDAD_DOMINIO_ID      DOMINIO_ID
IX_BLOQUES_DE_DISPONIBILIDAD_LOCALIDAD_ID    LOCALIDAD_ID
IX_RESERVACIONES_CLIENTE_ID                  CLIENTE_ID
IX_RESERVACIONES_DOMINIO_ID                  DOMINIO_ID
IX_RESERVACIONES_ESTADO_RESERVACION_ID       ESTADO_RESERVACION_ID
IX_RESERVACIONES_LOCALIDAD_ID                LOCALIDAD_ID
IX_RESERVACIONES_SERVICIO_ID                 SERVICIO_ID
PK_BLOQUES_DE_DISPONIBILIDAD                 BLOQUE_DISPONIBILIDAD_ID
PK_RESERVACIONES                             RESERVA_ID
UX_RESERVACIONES_BLOQUE                      BLOQUE_DISPONIBILIDAD_ID

10 rows selected.

PL/SQL procedure successfully completed.

====================================================================
CONSULTA 1 (availability_repository, GET /public/{slug}/availability): bloques libres futuros de un dominio
====================================================================
--- 3. ANTES (EXPLAIN PLAN)

Explained.

PLAN_TABLE_OUTPUT
______________________________________________________________________________________________________________
Plan hash value: 1803156475

-----------------------------------------------------------------------------------------------------------
| Id  | Operation                         | Name                  | Rows  | Bytes | Cost (%CPU)| Time     |
-----------------------------------------------------------------------------------------------------------
|   0 | SELECT STATEMENT                  |                       |   891 | 79299 |    13  (31)| 00:00:01 |
|   1 |  SORT ORDER BY                    |                       |   891 | 79299 |    13  (31)| 00:00:01 |
|*  2 |   FILTER                          |                       |       |       |            |          |
|*  3 |    HASH JOIN OUTER                |                       |   891 | 79299 |    12  (25)| 00:00:01 |
|   4 |     JOIN FILTER CREATE            | :BF0000               |   891 | 71280 |     6  (17)| 00:00:01 |
|*  5 |      HASH JOIN                    |                       |   891 | 71280 |     6  (17)| 00:00:01 |
|   6 |       TABLE ACCESS STORAGE FULL   | LOCALIDADES           |    50 |   850 |     2   (0)| 00:00:01 |
|   7 |       NESTED LOOPS                |                       |   891 | 56133 |     4  (25)| 00:00:01 |
|   8 |        TABLE ACCESS BY INDEX ROWID| DOMINIOS              |     1 |    19 |     1   (0)| 00:00:01 |
|*  9 |         INDEX UNIQUE SCAN         | UQ_DOMINIOS_SLUG      |     1 |       |     0   (0)| 00:00:01 |
|* 10 |        TABLE ACCESS STORAGE FULL  | PERF_BLOQUES          |   891 | 39204 |     3  (34)| 00:00:01 |
|  11 |     VIEW                          |                       | 98000 |   861K|     5  (20)| 00:00:01 |
|* 12 |      HASH JOIN                    |                       | 98000 |  3541K|     5  (20)| 00:00:01 |
|  13 |       JOIN FILTER CREATE          | :BF0001               |    49 |  1225 |     2   (0)| 00:00:01 |
|* 14 |        TABLE ACCESS STORAGE FULL  | ESTADOS_RESERVACIONES |    49 |  1225 |     2   (0)| 00:00:01 |
|  15 |       JOIN FILTER USE             | :BF0000               |   100K|  1171K|     3  (34)| 00:00:01 |
|  16 |        JOIN FILTER USE            | :BF0001               |   100K|  1171K|     3  (34)| 00:00:01 |
|* 17 |         TABLE ACCESS STORAGE FULL | PERF_RESERVACIONES    |   100K|  1171K|     3  (34)| 00:00:01 |
-----------------------------------------------------------------------------------------------------------

Predicate Information (identified by operation id):
---------------------------------------------------

   2 - filter(CASE  WHEN "R"."RESERVA_ID" IS NOT NULL THEN 1 ELSE 0 END =0)
   3 - access("R"."BLOQUE_DISPONIBILIDAD_ID"(+)="B"."BLOQUE_ID")
   5 - access("L"."LOCALIDAD_ID"="B"."LOCALIDAD_ID")
   9 - access("D"."SLUG"=:SLUG)
  10 - storage("D"."DOMINIO_ID"="B"."DOMINIO_ID" AND "B"."ACTIVO"=1 AND
              "B"."FECHA_INICIO">CAST(SYSDATE@! AS TIMESTAMP))
       filter("D"."DOMINIO_ID"="B"."DOMINIO_ID" AND "B"."ACTIVO"=1 AND
              "B"."FECHA_INICIO">CAST(SYSDATE@! AS TIMESTAMP))
  12 - access("ER2"."ESTADO_RESERVACION_ID"="R0"."ESTADO_RESERVACION_ID")
  14 - storage("ER2"."NOMBRE"<>'cancelada')
       filter("ER2"."NOMBRE"<>'cancelada')
  17 - storage(SYS_OP_BLOOM_FILTER_LIST(SYS_OP_BLOOM_FILTER(:BF0001,"R0"."ESTADO_RESERVACION_ID"),S
              YS_OP_BLOOM_FILTER(:BF0000,"R0"."BLOQUE_DISPONIBILIDAD_ID")))
       filter(SYS_OP_BLOOM_FILTER_LIST(SYS_OP_BLOOM_FILTER(:BF0001,"R0"."ESTADO_RESERVACION_ID"),SY
              S_OP_BLOOM_FILTER(:BF0000,"R0"."BLOQUE_DISPONIBILIDAD_ID")))

SQL Analysis Report (identified by operation id/Query Block Name/Object Alias):
-------------------------------------------------------------------------------

  14 -  SEL$6BD737F4 / "ER2"@"SEL$5"
           -  The following columns have predicates which preclude their
              use as keys in index range scan. Consider rewriting the
              predicates.
                "NOMBRE"

52 rows selected.

====================================================================
CONSULTA 2 (booking_repository.list_by_tenant, GET /bookings): pagina 1 de reservaciones confirmadas de un dominio
====================================================================
--- 4. ANTES (EXPLAIN PLAN)

Explained.

PLAN_TABLE_OUTPUT
________________________________________________________________________________________________________________________________________________________________________________________________________
Plan hash value: 3323599549

---------------------------------------------------------------------------------------------------------------------------------
| Id  | Operation                                     | Name                            | Rows  | Bytes | Cost (%CPU)| Time     |
---------------------------------------------------------------------------------------------------------------------------------
|   0 | SELECT STATEMENT                              |                                 |    20 | 15200 |    91  (47)| 00:00:01 |
|   1 |  RESULT CACHE                                 | ah8tsu0d72t55b6ma7hktm1h3t      |    20 | 15200 |    91  (47)| 00:00:01 |
|*  2 |   VIEW                                        |                                 |    20 | 15200 |    91  (47)| 00:00:01 |
|*  3 |    WINDOW SORT PUSHED RANK                    |                                 |    40 |  6680 |    91  (47)| 00:00:01 |
|   4 |     MERGE JOIN OUTER                          |                                 |    40 |  6680 |    90  (46)| 00:00:01 |
|*  5 |      HASH JOIN                                |                                 |    40 |  6680 |    10  (10)| 00:00:01 |
|*  6 |       HASH JOIN                               |                                 |    40 |  6000 |     8  (13)| 00:00:01 |
|*  7 |        HASH JOIN                              |                                 |    40 |  5040 |     6  (17)| 00:00:01 |
|   8 |         NESTED LOOPS                          |                                 |    40 |  4080 |     4  (25)| 00:00:01 |
|   9 |          NESTED LOOPS                         |                                 |     1 |    28 |     1   (0)| 00:00:01 |
|  10 |           TABLE ACCESS BY INDEX ROWID         | ESTADOS_RESERVACIONES           |     1 |    25 |     1   (0)| 00:00:01 |
|* 11 |            INDEX UNIQUE SCAN                  | UQ_ESTADOS_RESERVACIONES_NOMBRE |     1 |       |     0   (0)| 00:00:01 |
|* 12 |           INDEX UNIQUE SCAN                   | PK_DOMINIOS                     |     1 |     3 |     0   (0)| 00:00:01 |
|* 13 |          TABLE ACCESS STORAGE FULL            | PERF_RESERVACIONES              |    40 |  2960 |     3  (34)| 00:00:01 |
|  14 |         TABLE ACCESS STORAGE FULL             | CLIENTES                        |    50 |  1200 |     2   (0)| 00:00:01 |
|  15 |        TABLE ACCESS STORAGE FULL              | SERVICIOS                       |    50 |  1200 |     2   (0)| 00:00:01 |
|  16 |       TABLE ACCESS STORAGE FULL               | LOCALIDADES                     |    50 |   850 |     2   (0)| 00:00:01 |
|  17 |      BUFFER SORT                              |                                 |     1 |       |    89  (48)| 00:00:01 |
|  18 |       VIEW                                    | VW_LAT_163BE100                 |     1 |       |     2  (50)| 00:00:01 |
|  19 |        VIEW                                   | VW_LAT_7C006CC6                 |     1 |       |     2  (50)| 00:00:01 |
|* 20 |         COUNT STOPKEY                         |                                 |       |       |            |          |
|  21 |          VIEW                                 |                                 |     1 |       |     2  (50)| 00:00:01 |
|* 22 |           SORT ORDER BY STOPKEY               |                                 |     1 |    30 |     2  (50)| 00:00:01 |
|  23 |            TABLE ACCESS BY INDEX ROWID BATCHED| CLIENTES_CORREOS                |     1 |    30 |     1   (0)| 00:00:01 |
|  24 |             SORT CLUSTER BY ROWID             |                                 |     1 |       |     0   (0)| 00:00:01 |
|* 25 |              INDEX RANGE SCAN                 | IX_CLIENTES_CORREOS_CLIENTE_ID  |     1 |       |     0   (0)| 00:00:01 |
---------------------------------------------------------------------------------------------------------------------------------

Predicate Information (identified by operation id):
---------------------------------------------------

   2 - filter("from$_subquery$_002"."rowlimit_$$_rownumber"<=20 AND "from$_subquery$_002"."rowlimit_$$_rownumber">0)
   3 - filter(ROW_NUMBER() OVER ( ORDER BY "R"."FECHA_INICIO" DESC ,"R"."RESERVA_ID" DESC )<=20)
   5 - access("L"."LOCALIDAD_ID"="R"."LOCALIDAD_ID")
   6 - access("S"."SERVICIO_ID"="R"."SERVICIO_ID")
   7 - access("C"."CLIENTE_ID"="R"."CLIENTE_ID")
  11 - access("ER"."NOMBRE"='confirmada')
  12 - access("D"."DOMINIO_ID"=TO_NUMBER(:DOM))
  13 - storage("ER"."ESTADO_RESERVACION_ID"="R"."ESTADO_RESERVACION_ID" AND "R"."DOMINIO_ID"=TO_NUMBER(:DOM))
       filter("ER"."ESTADO_RESERVACION_ID"="R"."ESTADO_RESERVACION_ID" AND "R"."DOMINIO_ID"=TO_NUMBER(:DOM))
  20 - filter(ROWNUM<=1)
  22 - filter(ROWNUM<=1)
  25 - access("CC"."CLIENTE_ID"="C"."CLIENTE_ID")

Result Cache Information (identified by operation id):
------------------------------------------------------

   1 - column-count=12; dependencies=(CITARI.ESTADOS_RESERVACIONES, CITARI.DOMINIOS, CITARI.CLIENTES, CITARI.CLIENTES_CORREOS, CITARI.SERVICIOS); parameters=(nls, :DOM); name="SELECT /*+ NO_RESULT_CAC

53 rows selected.

=== 5. MEJORAS (solo sobre las copias PERF_)

Index IX_PERF_BLOQUES_DOM_ACT_FECHA created.

Index IX_PERF_RESERV_DOM_FECHA created.

PL/SQL procedure successfully completed.

--- 6. DESPUES Consulta 1 (EXPLAIN PLAN)

Explained.

PLAN_TABLE_OUTPUT
______________________________________________________________________________________________________________
Plan hash value: 1803156475

-----------------------------------------------------------------------------------------------------------
| Id  | Operation                         | Name                  | Rows  | Bytes | Cost (%CPU)| Time     |
-----------------------------------------------------------------------------------------------------------
|   0 | SELECT STATEMENT                  |                       |   903 | 80367 |    13  (31)| 00:00:01 |
|   1 |  SORT ORDER BY                    |                       |   903 | 80367 |    13  (31)| 00:00:01 |
|*  2 |   FILTER                          |                       |       |       |            |          |
|*  3 |    HASH JOIN OUTER                |                       |   903 | 80367 |    12  (25)| 00:00:01 |
|   4 |     JOIN FILTER CREATE            | :BF0000               |   903 | 72240 |     6  (17)| 00:00:01 |
|*  5 |      HASH JOIN                    |                       |   903 | 72240 |     6  (17)| 00:00:01 |
|   6 |       TABLE ACCESS STORAGE FULL   | LOCALIDADES           |    50 |   850 |     2   (0)| 00:00:01 |
|   7 |       NESTED LOOPS                |                       |   903 | 56889 |     4  (25)| 00:00:01 |
|   8 |        TABLE ACCESS BY INDEX ROWID| DOMINIOS              |     1 |    19 |     1   (0)| 00:00:01 |
|*  9 |         INDEX UNIQUE SCAN         | UQ_DOMINIOS_SLUG      |     1 |       |     0   (0)| 00:00:01 |
|* 10 |        TABLE ACCESS STORAGE FULL  | PERF_BLOQUES          |   903 | 39732 |     3  (34)| 00:00:01 |
|  11 |     VIEW                          |                       | 98000 |   861K|     5  (20)| 00:00:01 |
|* 12 |      HASH JOIN                    |                       | 98000 |  3541K|     5  (20)| 00:00:01 |
|  13 |       JOIN FILTER CREATE          | :BF0001               |    49 |  1225 |     2   (0)| 00:00:01 |
|* 14 |        TABLE ACCESS STORAGE FULL  | ESTADOS_RESERVACIONES |    49 |  1225 |     2   (0)| 00:00:01 |
|  15 |       JOIN FILTER USE             | :BF0000               |   100K|  1171K|     3  (34)| 00:00:01 |
|  16 |        JOIN FILTER USE            | :BF0001               |   100K|  1171K|     3  (34)| 00:00:01 |
|* 17 |         TABLE ACCESS STORAGE FULL | PERF_RESERVACIONES    |   100K|  1171K|     3  (34)| 00:00:01 |
-----------------------------------------------------------------------------------------------------------

Predicate Information (identified by operation id):
---------------------------------------------------

   2 - filter(CASE  WHEN "R"."RESERVA_ID" IS NOT NULL THEN 1 ELSE 0 END =0)
   3 - access("R"."BLOQUE_DISPONIBILIDAD_ID"(+)="B"."BLOQUE_ID")
   5 - access("L"."LOCALIDAD_ID"="B"."LOCALIDAD_ID")
   9 - access("D"."SLUG"=:SLUG)
  10 - storage("D"."DOMINIO_ID"="B"."DOMINIO_ID" AND "B"."ACTIVO"=1 AND
              "B"."FECHA_INICIO">CAST(SYSDATE@! AS TIMESTAMP))
       filter("D"."DOMINIO_ID"="B"."DOMINIO_ID" AND "B"."ACTIVO"=1 AND
              "B"."FECHA_INICIO">CAST(SYSDATE@! AS TIMESTAMP))
  12 - access("ER2"."ESTADO_RESERVACION_ID"="R0"."ESTADO_RESERVACION_ID")
  14 - storage("ER2"."NOMBRE"<>'cancelada')
       filter("ER2"."NOMBRE"<>'cancelada')
  17 - storage(SYS_OP_BLOOM_FILTER_LIST(SYS_OP_BLOOM_FILTER(:BF0001,"R0"."ESTADO_RESERVACION_ID"),S
              YS_OP_BLOOM_FILTER(:BF0000,"R0"."BLOQUE_DISPONIBILIDAD_ID")))
       filter(SYS_OP_BLOOM_FILTER_LIST(SYS_OP_BLOOM_FILTER(:BF0001,"R0"."ESTADO_RESERVACION_ID"),SY
              S_OP_BLOOM_FILTER(:BF0000,"R0"."BLOQUE_DISPONIBILIDAD_ID")))

SQL Analysis Report (identified by operation id/Query Block Name/Object Alias):
-------------------------------------------------------------------------------

  14 -  SEL$6BD737F4 / "ER2"@"SEL$5"
           -  The following columns have predicates which preclude their
              use as keys in index range scan. Consider rewriting the
              predicates.
                "NOMBRE"

52 rows selected.

--- 7. DESPUES Consulta 2 (EXPLAIN PLAN)

Explained.

PLAN_TABLE_OUTPUT
________________________________________________________________________________________________________________________________________________________________________________________________________
Plan hash value: 1462564861

-------------------------------------------------------------------------------------------------------------------------
| Id  | Operation                             | Name                            | Rows  | Bytes | Cost (%CPU)| Time     |
-------------------------------------------------------------------------------------------------------------------------
|   0 | SELECT STATEMENT                      |                                 |    20 | 15200 |    89  (24)| 00:00:01 |
|   1 |  RESULT CACHE                         | ah8tsu0d72t55b6ma7hktm1h3t      |    20 | 15200 |    89  (24)| 00:00:01 |
|   2 |   SORT ORDER BY                       |                                 |    20 | 15200 |    89  (24)| 00:00:01 |
|*  3 |    VIEW                               |                                 |    20 | 15200 |    88  (23)| 00:00:01 |
|*  4 |     WINDOW NOSORT STOPKEY             |                                 |    20 |  3900 |    88  (23)| 00:00:01 |
|   5 |      NESTED LOOPS OUTER               |                                 |    20 |  3900 |    88  (23)| 00:00:01 |
|   6 |       NESTED LOOPS                    |                                 |    20 |  3900 |    48   (0)| 00:00:01 |
|   7 |        NESTED LOOPS                   |                                 |    40 |  6840 |    44   (0)| 00:00:01 |
|   8 |         NESTED LOOPS                  |                                 |    40 |  5880 |    41   (3)| 00:00:01 |
|   9 |          NESTED LOOPS                 |                                 |  1000 |   126K|     4  (25)| 00:00:01 |
|  10 |           NESTED LOOPS                |                                 |     1 |    28 |     1   (0)| 00:00:01 |
|  11 |            TABLE ACCESS BY INDEX ROWID| ESTADOS_RESERVACIONES           |     1 |    25 |     1   (0)| 00:00:01 |
|* 12 |             INDEX UNIQUE SCAN         | UQ_ESTADOS_RESERVACIONES_NOMBRE |     1 |       |     0   (0)| 00:00:01 |
|* 13 |            INDEX UNIQUE SCAN          | PK_DOMINIOS                     |     1 |     3 |     0   (0)| 00:00:01 |
|* 14 |           TABLE ACCESS BY INDEX ROWID | PERF_RESERVACIONES              |    20 |  1480 |   178   (0)| 00:00:01 |
|* 15 |            INDEX RANGE SCAN           | IX_PERF_RESERV_DOM_FECHA        |  1000 |       |     6   (0)| 00:00:01 |
|  16 |          TABLE ACCESS BY INDEX ROWID  | LOCALIDADES                     |     1 |    17 |     1   (0)| 00:00:01 |
|* 17 |           INDEX UNIQUE SCAN           | PK_LOCALIDADES                  |     1 |       |     0   (0)| 00:00:01 |
|  18 |         TABLE ACCESS BY INDEX ROWID   | SERVICIOS                       |     1 |    24 |     1   (0)| 00:00:01 |
|* 19 |          INDEX UNIQUE SCAN            | PK_SERVICIOS                    |     1 |       |     0   (0)| 00:00:01 |
|  20 |        TABLE ACCESS BY INDEX ROWID    | CLIENTES                        |     1 |    24 |     1   (0)| 00:00:01 |
|* 21 |         INDEX UNIQUE SCAN             | PK_CLIENTES                     |     1 |       |     0   (0)| 00:00:01 |
|  22 |       VIEW                            | VW_LAT_163BE100                 |     1 |       |     2  (50)| 00:00:01 |
|  23 |        VIEW                           | VW_LAT_7C006CC6                 |     1 |       |     2  (50)| 00:00:01 |
|* 24 |         COUNT STOPKEY                 |                                 |       |       |            |          |
|  25 |          VIEW                         |                                 |     1 |       |     2  (50)| 00:00:01 |
|* 26 |           SORT ORDER BY STOPKEY       |                                 |     1 |    30 |     2  (50)| 00:00:01 |
|  27 |            TABLE ACCESS BY INDEX ROWID| CLIENTES_CORREOS                |     1 |    30 |     1   (0)| 00:00:01 |
|  28 |             SORT CLUSTER BY ROWID     |                                 |     1 |       |     0   (0)| 00:00:01 |
|* 29 |              INDEX RANGE SCAN         | IX_CLIENTES_CORREOS_CLIENTE_ID  |     1 |       |     0   (0)| 00:00:01 |
-------------------------------------------------------------------------------------------------------------------------

Predicate Information (identified by operation id):
---------------------------------------------------

   3 - filter("from$_subquery$_002"."rowlimit_$$_rownumber"<=20 AND
              "from$_subquery$_002"."rowlimit_$$_rownumber">0)
   4 - filter(ROW_NUMBER() OVER ( ORDER BY SYS_OP_DESCEND("FECHA_INICIO"),SYS_OP_DESCEND("RESERVA_ID"))<=20)
  12 - access("ER"."NOMBRE"='confirmada')
  13 - access("D"."DOMINIO_ID"=TO_NUMBER(:DOM))
  14 - filter("ER"."ESTADO_RESERVACION_ID"="R"."ESTADO_RESERVACION_ID")
  15 - access("R"."DOMINIO_ID"=TO_NUMBER(:DOM))
  17 - access("L"."LOCALIDAD_ID"="R"."LOCALIDAD_ID")
  19 - access("S"."SERVICIO_ID"="R"."SERVICIO_ID")
  21 - access("C"."CLIENTE_ID"="R"."CLIENTE_ID")
  24 - filter(ROWNUM<=1)
  26 - filter(ROWNUM<=1)
  29 - access("CC"."CLIENTE_ID"="C"."CLIENTE_ID")

Result Cache Information (identified by operation id):
------------------------------------------------------

   1 - column-count=12; dependencies=(CITARI.ESTADOS_RESERVACIONES, CITARI.DOMINIOS, CITARI.CLIENTES, CITARI.CLIENTES_CORREOS, CITARI.SERVICIOS); parameters=(nls, :DOM); name="SELECT /*+ NO_RESULT_CAC

58 rows selected.

=== 8. Tamano de las copias y sus indices (listo para excluir de la exportacion de P4)

SEGMENT_NAME                     SEGMENT_TYPE         MB
________________________________ _______________ _______
IX_PERF_BLOQUES_DOM_ACT_FECHA    INDEX                 4
IX_PERF_RESERV_DOM_FECHA         INDEX                 4
IX_PERF_BLOQUES_DOMINIO_ID       INDEX                 2
IX_PERF_BLOQUES_LOCALIDAD_ID     INDEX                 2
IX_PERF_RESERV_DOMINIO_ID        INDEX                 2
IX_PERF_RESERV_SERVICIO_ID       INDEX                 2
IX_PERF_RESERV_LOCALIDAD_ID      INDEX                 2
IX_PERF_RESERV_ESTADO_ID         INDEX                 2
UX_PERF_RESERV_BLOQUE            INDEX                 2
PK_PERF_RESERVACIONES            INDEX                 2
PK_PERF_BLOQUES                  INDEX                 2
IX_PERF_RESERV_CLIENTE_ID        INDEX                 2
PERF_RESERVACIONES               TABLE              0.25
PERF_BLOQUES                     TABLE              0.25

14 rows selected.

   MB_TOTAL_PERF
________________
            28.5

1 row selected.

```

## 5. 043-medicion-admin.sql (ADMIN): medición real, 20 ejecuciones por variante, ANTES con los índices nuevos INVISIBLE y DESPUÉS con ellos VISIBLE

```
===== ESTADO ANTES: indices nuevos invisibles =====
--- Q1_ORIGINAL_ANTES

VARIANTE                EJEC    LECTURAS_LOGICAS_POR_EJEC    MS_POR_EJEC    CPU_MS_POR_EJEC    FILAS    PLAN_HASH_VALUE
____________________ _______ ____________________________ ______________ __________________ ________ __________________
Q1_ORIGINAL_ANTES         20                           84           6.15               6.13      400         1803156475

PLAN_TABLE_OUTPUT
___________________________________________________________________________________________________________________________________________________
SQL_ID  1awnbudt0f3w8, child number 0
-------------------------------------
SELECT /*+ GATHER_PLAN_STATISTICS NO_RESULT_CACHE */
'Q1_ORIGINAL_ANTES' AS ETIQUETA, BLOQUE_ID, FECHA_DE_BLOQUE,
FECHA_INICIO, FECHA_FINAL, RESERVADO, LOCALIDAD_ID, LOCALIDAD_NOMBRE
FROM CITARI.PERF_V_ESTADO_DISPONIBILIDAD WHERE DOMINIO_SLUG = :B1 AND
BLOQUE_ACTIVO = 1 AND RESERVADO = 0 AND FECHA_INICIO > CAST(SYSDATE AS
TIMESTAMP) ORDER BY FECHA_DE_BLOQUE, FECHA_INICIO

Plan hash value: 1803156475

------------------------------------------------------------------------------------------------------------------------------------------------
| Id  | Operation                         | Name                  | Starts | E-Rows | A-Rows |   A-Time   | Buffers |  OMem |  1Mem | Used-Mem |
------------------------------------------------------------------------------------------------------------------------------------------------
|   0 | SELECT STATEMENT                  |                       |      1 |        |    400 |00:00:00.01 |      68 |       |       |          |
|   1 |  SORT ORDER BY                    |                       |      1 |    903 |    400 |00:00:00.01 |      68 | 46080 | 46080 |40960  (0)|
|*  2 |   FILTER                          |                       |      1 |        |    400 |00:00:00.01 |      68 |       |       |          |
|*  3 |    HASH JOIN OUTER                |                       |      1 |    903 |   1000 |00:00:00.01 |      68 |  2285K|  2285K| 4507K (0)|
|   4 |     JOIN FILTER CREATE            | :BF0000               |      1 |    903 |   1000 |00:00:00.01 |      35 |       |       |          |
|*  5 |      HASH JOIN                    |                       |      1 |    903 |   1000 |00:00:00.01 |      35 |  3221K|  3221K| 6114K (0)|
|   6 |       TABLE ACCESS STORAGE FULL   | LOCALIDADES           |      1 |     50 |     50 |00:00:00.01 |       6 |       |       |          |
|   7 |       NESTED LOOPS                |                       |      1 |    903 |   1000 |00:00:00.01 |      29 |       |       |          |
|   8 |        TABLE ACCESS BY INDEX ROWID| DOMINIOS              |      1 |      1 |      1 |00:00:00.01 |       2 |       |       |          |
|*  9 |         INDEX UNIQUE SCAN         | UQ_DOMINIOS_SLUG      |      1 |      1 |      1 |00:00:00.01 |       1 |  1028K|  1028K|          |
|* 10 |        TABLE ACCESS STORAGE FULL  | PERF_BLOQUES          |      1 |    903 |   1000 |00:00:00.01 |      27 |       |       |          |
|  11 |     VIEW                          |                       |      1 |  98000 |  30010 |00:00:00.01 |      33 |       |       |          |
|* 12 |      HASH JOIN                    |                       |      1 |  98000 |  30010 |00:00:00.01 |      33 |  5444K|  5444K| 4386K (0)|
|  13 |       JOIN FILTER CREATE          | :BF0001               |      1 |     49 |     49 |00:00:00.01 |       6 |       |       |          |
|* 14 |        TABLE ACCESS STORAGE FULL  | ESTADOS_RESERVACIONES |      1 |     49 |     49 |00:00:00.01 |       6 |       |       |          |
|  15 |       JOIN FILTER USE             | :BF0000               |      1 |    100K|  37358 |00:00:00.01 |      27 |       |       |          |
|  16 |        JOIN FILTER USE            | :BF0001               |      1 |    100K|  37358 |00:00:00.01 |      27 |       |       |          |
|* 17 |         TABLE ACCESS STORAGE FULL | PERF_RESERVACIONES    |      1 |    100K|  37358 |00:00:00.01 |      27 |       |       |          |
------------------------------------------------------------------------------------------------------------------------------------------------

Predicate Information (identified by operation id):
---------------------------------------------------

   2 - filter(CASE  WHEN "R"."RESERVA_ID" IS NOT NULL THEN 1 ELSE 0 END =0)
   3 - access("R"."BLOQUE_DISPONIBILIDAD_ID"="B"."BLOQUE_ID")
   5 - access("L"."LOCALIDAD_ID"="B"."LOCALIDAD_ID")
   9 - access("D"."SLUG"=:B1)
  10 - storage(("D"."DOMINIO_ID"="B"."DOMINIO_ID" AND "B"."ACTIVO"=1 AND "B"."FECHA_INICIO">CAST(SYSDATE@! AS TIMESTAMP)))
       filter(("D"."DOMINIO_ID"="B"."DOMINIO_ID" AND "B"."ACTIVO"=1 AND "B"."FECHA_INICIO">CAST(SYSDATE@! AS TIMESTAMP)))
  12 - access("ER2"."ESTADO_RESERVACION_ID"="R0"."ESTADO_RESERVACION_ID")
  14 - storage("ER2"."NOMBRE"<>'cancelada')
       filter("ER2"."NOMBRE"<>'cancelada')
  17 - storage(SYS_OP_BLOOM_FILTER_LIST(SYS_OP_BLOOM_FILTER(:BF0001,"R0"."ESTADO_RESERVACION_ID"),SYS_OP_BLOOM_FILTER(:BF0000,"R0"."BLOQ
              UE_DISPONIBILIDAD_ID")))
       filter(SYS_OP_BLOOM_FILTER_LIST(SYS_OP_BLOOM_FILTER(:BF0001,"R0"."ESTADO_RESERVACION_ID"),SYS_OP_BLOOM_FILTER(:BF0000,"R0"."BLOQU
              E_DISPONIBILIDAD_ID")))

--- Q1_REESCRITA_ANTES

VARIANTE                 EJEC    LECTURAS_LOGICAS_POR_EJEC    MS_POR_EJEC    CPU_MS_POR_EJEC    FILAS    PLAN_HASH_VALUE
_____________________ _______ ____________________________ ______________ __________________ ________ __________________
Q1_REESCRITA_ANTES         20                           69           5.71               5.69      400         2772074859

PLAN_TABLE_OUTPUT
___________________________________________________________________________________________________________________________________________________
SQL_ID  dcv0x9k5hgy07, child number 0
-------------------------------------
SELECT /*+ GATHER_PLAN_STATISTICS NO_RESULT_CACHE */
'Q1_REESCRITA_ANTES' AS ETIQUETA, B.BLOQUE_ID, B.FECHA_DE_BLOQUE,
B.FECHA_INICIO, B.FECHA_FINAL, 0 AS RESERVADO, B.LOCALIDAD_ID, L.NOMBRE
AS LOCALIDAD_NOMBRE FROM CITARI.PERF_BLOQUES B JOIN CITARI.LOCALIDADES
L ON L.LOCALIDAD_ID = B.LOCALIDAD_ID JOIN CITARI.DOMINIOS D ON
D.DOMINIO_ID = B.DOMINIO_ID WHERE D.SLUG = :B1 AND B.ACTIVO = 1 AND
B.FECHA_INICIO > CAST(SYSDATE AS TIMESTAMP) AND NOT EXISTS (SELECT 1
FROM CITARI.PERF_RESERVACIONES R JOIN CITARI.ESTADOS_RESERVACIONES ER
ON ER.ESTADO_RESERVACION_ID = R.ESTADO_RESERVACION_ID WHERE
R.BLOQUE_DISPONIBILIDAD_ID = B.BLOQUE_ID AND ER.NOMBRE <> 'cancelada')
ORDER BY B.FECHA_DE_BLOQUE, B.FECHA_INICIO

Plan hash value: 2772074859

------------------------------------------------------------------------------------------------------------------------------------------------
| Id  | Operation                         | Name                  | Starts | E-Rows | A-Rows |   A-Time   | Buffers |  OMem |  1Mem | Used-Mem |
------------------------------------------------------------------------------------------------------------------------------------------------
|   0 | SELECT STATEMENT                  |                       |      1 |        |    400 |00:00:00.01 |      68 |       |       |          |
|   1 |  SORT ORDER BY                    |                       |      1 |      9 |    400 |00:00:00.01 |      68 | 48128 | 48128 |43008  (0)|
|*  2 |   HASH JOIN                       |                       |      1 |      9 |    400 |00:00:00.01 |      68 |  2486K|  2486K|  773K (0)|
|   3 |    JOIN FILTER CREATE             | :BF0000               |      1 |      9 |    400 |00:00:00.01 |      62 |       |       |          |
|*  4 |     HASH JOIN ANTI                |                       |      1 |      9 |    400 |00:00:00.01 |      62 |  2534K|  2534K| 4374K (0)|
|   5 |      JOIN FILTER CREATE           | :BF0001               |      1 |    903 |   1000 |00:00:00.01 |      29 |       |       |          |
|   6 |       NESTED LOOPS                |                       |      1 |    903 |   1000 |00:00:00.01 |      29 |       |       |          |
|   7 |        TABLE ACCESS BY INDEX ROWID| DOMINIOS              |      1 |      1 |      1 |00:00:00.01 |       2 |       |       |          |
|*  8 |         INDEX UNIQUE SCAN         | UQ_DOMINIOS_SLUG      |      1 |      1 |      1 |00:00:00.01 |       1 |  1028K|  1028K|          |
|*  9 |        TABLE ACCESS STORAGE FULL  | PERF_BLOQUES          |      1 |    903 |   1000 |00:00:00.01 |      27 |       |       |          |
|  10 |      VIEW                         | VW_SQ_1               |      1 |  98000 |  30010 |00:00:00.01 |      33 |       |       |          |
|* 11 |       HASH JOIN                   |                       |      1 |  98000 |  30010 |00:00:00.01 |      33 |  5444K|  5444K| 4385K (0)|
|  12 |        JOIN FILTER CREATE         | :BF0002               |      1 |     49 |     49 |00:00:00.01 |       6 |       |       |          |
|* 13 |         TABLE ACCESS STORAGE FULL | ESTADOS_RESERVACIONES |      1 |     49 |     49 |00:00:00.01 |       6 |       |       |          |
|  14 |        JOIN FILTER USE            | :BF0001               |      1 |    100K|  37358 |00:00:00.01 |      27 |       |       |          |
|  15 |         JOIN FILTER USE           | :BF0002               |      1 |    100K|  37358 |00:00:00.01 |      27 |       |       |          |
|* 16 |          TABLE ACCESS STORAGE FULL| PERF_RESERVACIONES    |      1 |    100K|  37358 |00:00:00.01 |      27 |       |       |          |
|  17 |    JOIN FILTER USE                | :BF0000               |      1 |     50 |     50 |00:00:00.01 |       6 |       |       |          |
|* 18 |     TABLE ACCESS STORAGE FULL     | LOCALIDADES           |      1 |     50 |     50 |00:00:00.01 |       6 |       |       |          |
------------------------------------------------------------------------------------------------------------------------------------------------

Predicate Information (identified by operation id):
---------------------------------------------------

   2 - access("L"."LOCALIDAD_ID"="B"."LOCALIDAD_ID")
   4 - access("ITEM_1"="B"."BLOQUE_ID")
   8 - access("D"."SLUG"=:B1)
   9 - storage(("D"."DOMINIO_ID"="B"."DOMINIO_ID" AND "B"."ACTIVO"=1 AND "B"."FECHA_INICIO">CAST(SYSDATE@! AS TIMESTAMP)))
       filter(("D"."DOMINIO_ID"="B"."DOMINIO_ID" AND "B"."ACTIVO"=1 AND "B"."FECHA_INICIO">CAST(SYSDATE@! AS TIMESTAMP)))
  11 - access("ER"."ESTADO_RESERVACION_ID"="R"."ESTADO_RESERVACION_ID")
  13 - storage("ER"."NOMBRE"<>'cancelada')
       filter("ER"."NOMBRE"<>'cancelada')
  16 - storage(SYS_OP_BLOOM_FILTER_LIST(SYS_OP_BLOOM_FILTER(:BF0002,"R"."ESTADO_RESERVACION_ID"),SYS_OP_BLOOM_FILTER(:BF0001,"R"."BLOQUE
              _DISPONIBILIDAD_ID")))
       filter(SYS_OP_BLOOM_FILTER_LIST(SYS_OP_BLOOM_FILTER(:BF0002,"R"."ESTADO_RESERVACION_ID"),SYS_OP_BLOOM_FILTER(:BF0001,"R"."BLOQUE_
              DISPONIBILIDAD_ID")))
  18 - storage(SYS_OP_BLOOM_FILTER(:BF0000,"L"."LOCALIDAD_ID"))
       filter(SYS_OP_BLOOM_FILTER(:BF0000,"L"."LOCALIDAD_ID"))

--- Q2_ORIGINAL_ANTES

VARIANTE                EJEC    LECTURAS_LOGICAS_POR_EJEC    MS_POR_EJEC    CPU_MS_POR_EJEC    FILAS    PLAN_HASH_VALUE
____________________ _______ ____________________________ ______________ __________________ ________ __________________
Q2_ORIGINAL_ANTES         20                         4053          14.82              14.82       20         1019817698

PLAN_TABLE_OUTPUT
________________________________________________________________________________________________________________________________________________________________________
SQL_ID  gum1kyvjfratx, child number 0
-------------------------------------
SELECT /*+ GATHER_PLAN_STATISTICS NO_RESULT_CACHE */
'Q2_ORIGINAL_ANTES' AS ETIQUETA, V.RESERVA_ID, V.DOMINIO_ID,
V.LOCALIDAD_ID, V.SERVICIO_ID, V.LOCALIDAD_NOMBRE, V.CLIENTE_NOMBRE,
V.SERVICIO_NOMBRE, V.FECHA_INICIO, V.FECHA_FINAL, V.ESTADO,
V.NOTA_CLIENTE, V.CREADO_EN FROM CITARI.PERF_V_DETALLE_RESERVACIONES V
WHERE V.DOMINIO_ID = :B1 AND V.ESTADO = 'confirmada' ORDER BY
V.FECHA_INICIO DESC, V.RESERVA_ID DESC OFFSET 0 ROWS FETCH NEXT 20 ROWS
ONLY

Plan hash value: 1019817698

---------------------------------------------------------------------------------------------------------------------------------------------------------------------
| Id  | Operation                                    | Name                            | Starts | E-Rows | A-Rows |   A-Time   | Buffers |  OMem |  1Mem | Used-Mem |
---------------------------------------------------------------------------------------------------------------------------------------------------------------------
|   0 | SELECT STATEMENT                             |                                 |      1 |        |     20 |00:00:00.01 |    4048 |       |       |          |
|*  1 |  VIEW                                        |                                 |      1 |     20 |     20 |00:00:00.01 |    4048 |       |       |          |
|*  2 |   WINDOW SORT PUSHED RANK                    |                                 |      1 |     40 |     20 |00:00:00.01 |    4048 | 15360 | 15360 |14336  (0)|
|   3 |    MERGE JOIN OUTER                          |                                 |      1 |     40 |   2000 |00:00:00.01 |    4048 |       |       |          |
|*  4 |     HASH JOIN                                |                                 |      1 |     40 |   2000 |00:00:00.01 |      48 |  1715K|  1715K| 1472K (0)|
|*  5 |      HASH JOIN                               |                                 |      1 |     40 |   2000 |00:00:00.01 |      42 |  1765K|  1765K| 1306K (0)|
|*  6 |       HASH JOIN                              |                                 |      1 |     40 |   2000 |00:00:00.01 |      36 |  2058K|  2058K| 4365K (0)|
|   7 |        JOIN FILTER CREATE                    | :BF0000                         |      1 |     50 |     50 |00:00:00.01 |       9 |       |       |          |
|   8 |         NESTED LOOPS                         |                                 |      1 |     50 |     50 |00:00:00.01 |       9 |       |       |          |
|   9 |          NESTED LOOPS                        |                                 |      1 |      1 |      1 |00:00:00.01 |       3 |       |       |          |
|  10 |           TABLE ACCESS BY INDEX ROWID        | ESTADOS_RESERVACIONES           |      1 |      1 |      1 |00:00:00.01 |       2 |       |       |          |
|* 11 |            INDEX UNIQUE SCAN                 | UQ_ESTADOS_RESERVACIONES_NOMBRE |      1 |      1 |      1 |00:00:00.01 |       1 |  1028K|  1028K|          |
|* 12 |           INDEX UNIQUE SCAN                  | PK_DOMINIOS                     |      1 |      1 |      1 |00:00:00.01 |       1 |  1028K|  1028K|          |
|  13 |          TABLE ACCESS STORAGE FULL           | SERVICIOS                       |      1 |     50 |     50 |00:00:00.01 |       6 |       |       |          |
|  14 |        JOIN FILTER USE                       | :BF0000                         |      1 |   2000 |   2000 |00:00:00.01 |      27 |       |       |          |
|* 15 |         TABLE ACCESS STORAGE FULL            | PERF_RESERVACIONES              |      1 |   2000 |   2000 |00:00:00.01 |      27 |       |       |          |
|  16 |       TABLE ACCESS STORAGE FULL              | CLIENTES                        |      1 |     50 |     50 |00:00:00.01 |       6 |       |       |          |
|  17 |      TABLE ACCESS STORAGE FULL               | LOCALIDADES                     |      1 |     50 |     50 |00:00:00.01 |       6 |       |       |          |
|  18 |     BUFFER SORT                              |                                 |   2000 |      1 |   2000 |00:00:00.01 |    4000 |  2048 |  2048 | 2048  (0)|
|  19 |      VIEW                                    | VW_LAT_163BE100                 |   2000 |      1 |   2000 |00:00:00.01 |    4000 |       |       |          |
|  20 |       VIEW                                   | VW_LAT_7C006CC6                 |   2000 |      1 |   2000 |00:00:00.01 |    4000 |       |       |          |
|* 21 |        COUNT STOPKEY                         |                                 |   2000 |        |   2000 |00:00:00.01 |    4000 |       |       |          |
|  22 |         VIEW                                 |                                 |   2000 |      1 |   2000 |00:00:00.01 |    4000 |       |       |          |
|* 23 |          SORT ORDER BY STOPKEY               |                                 |   2000 |      1 |   2000 |00:00:00.01 |    4000 |  2048 |  2048 | 2048  (0)|
|  24 |           TABLE ACCESS BY INDEX ROWID BATCHED| CLIENTES_CORREOS                |   2000 |      1 |   2000 |00:00:00.01 |    4000 |       |       |          |
|  25 |            SORT CLUSTER BY ROWID             |                                 |   2000 |      1 |   2000 |00:00:00.01 |    2000 |  2048 |  2048 | 2048  (0)|
|* 26 |             INDEX RANGE SCAN                 | IX_CLIENTES_CORREOS_CLIENTE_ID  |   2000 |      1 |   2000 |00:00:00.01 |    2000 |  1028K|  1028K|          |
---------------------------------------------------------------------------------------------------------------------------------------------------------------------

Predicate Information (identified by operation id):
---------------------------------------------------

   1 - filter(("from$_subquery$_002"."rowlimit_$$_rownumber"<=20 AND "from$_subquery$_002"."rowlimit_$$_rownumber">0))
   2 - filter(ROW_NUMBER() OVER ( ORDER BY "R"."FECHA_INICIO" DESC ,"R"."RESERVA_ID" DESC )<=20)
   4 - access("L"."LOCALIDAD_ID"="R"."LOCALIDAD_ID")
   5 - access("C"."CLIENTE_ID"="R"."CLIENTE_ID")
   6 - access("ER"."ESTADO_RESERVACION_ID"="R"."ESTADO_RESERVACION_ID" AND "S"."SERVICIO_ID"="R"."SERVICIO_ID" AND "D"."DOMINIO_ID"="R"."DOMINIO_ID")
  11 - access("ER"."NOMBRE"='confirmada')
  12 - access("D"."DOMINIO_ID"=:B1)
  15 - storage(("R"."DOMINIO_ID"=:B1 AND SYS_OP_BLOOM_FILTER(:BF0000,"R"."ESTADO_RESERVACION_ID")))
       filter(("R"."DOMINIO_ID"=:B1 AND SYS_OP_BLOOM_FILTER(:BF0000,"R"."ESTADO_RESERVACION_ID")))
  21 - filter(ROWNUM<=1)
  23 - filter(ROWNUM<=1)
  26 - access("CC"."CLIENTE_ID"="C"."CLIENTE_ID")

===== ESTADO DESPUES: indices nuevos visibles =====
--- Q1_ORIGINAL_DESPUES

VARIANTE                  EJEC    LECTURAS_LOGICAS_POR_EJEC    MS_POR_EJEC    CPU_MS_POR_EJEC    FILAS    PLAN_HASH_VALUE
______________________ _______ ____________________________ ______________ __________________ ________ __________________
Q1_ORIGINAL_DESPUES         20                           78           6.04               6.06      400         1803156475

PLAN_TABLE_OUTPUT
___________________________________________________________________________________________________________________________________________________
SQL_ID  0v05anzn8vkg2, child number 0
-------------------------------------
SELECT /*+ GATHER_PLAN_STATISTICS NO_RESULT_CACHE */
'Q1_ORIGINAL_DESPUES' AS ETIQUETA, BLOQUE_ID, FECHA_DE_BLOQUE,
FECHA_INICIO, FECHA_FINAL, RESERVADO, LOCALIDAD_ID, LOCALIDAD_NOMBRE
FROM CITARI.PERF_V_ESTADO_DISPONIBILIDAD WHERE DOMINIO_SLUG = :B1 AND
BLOQUE_ACTIVO = 1 AND RESERVADO = 0 AND FECHA_INICIO > CAST(SYSDATE AS
TIMESTAMP) ORDER BY FECHA_DE_BLOQUE, FECHA_INICIO

Plan hash value: 1803156475

------------------------------------------------------------------------------------------------------------------------------------------------
| Id  | Operation                         | Name                  | Starts | E-Rows | A-Rows |   A-Time   | Buffers |  OMem |  1Mem | Used-Mem |
------------------------------------------------------------------------------------------------------------------------------------------------
|   0 | SELECT STATEMENT                  |                       |      1 |        |    400 |00:00:00.01 |      68 |       |       |          |
|   1 |  SORT ORDER BY                    |                       |      1 |    903 |    400 |00:00:00.01 |      68 | 48128 | 48128 |43008  (0)|
|*  2 |   FILTER                          |                       |      1 |        |    400 |00:00:00.01 |      68 |       |       |          |
|*  3 |    HASH JOIN OUTER                |                       |      1 |    903 |   1000 |00:00:00.01 |      68 |  2285K|  2285K| 4320K (0)|
|   4 |     JOIN FILTER CREATE            | :BF0000               |      1 |    903 |   1000 |00:00:00.01 |      35 |       |       |          |
|*  5 |      HASH JOIN                    |                       |      1 |    903 |   1000 |00:00:00.01 |      35 |  3221K|  3221K| 6121K (0)|
|   6 |       TABLE ACCESS STORAGE FULL   | LOCALIDADES           |      1 |     50 |     50 |00:00:00.01 |       6 |       |       |          |
|   7 |       NESTED LOOPS                |                       |      1 |    903 |   1000 |00:00:00.01 |      29 |       |       |          |
|   8 |        TABLE ACCESS BY INDEX ROWID| DOMINIOS              |      1 |      1 |      1 |00:00:00.01 |       2 |       |       |          |
|*  9 |         INDEX UNIQUE SCAN         | UQ_DOMINIOS_SLUG      |      1 |      1 |      1 |00:00:00.01 |       1 |  1028K|  1028K|          |
|* 10 |        TABLE ACCESS STORAGE FULL  | PERF_BLOQUES          |      1 |    903 |   1000 |00:00:00.01 |      27 |       |       |          |
|  11 |     VIEW                          |                       |      1 |  98000 |  30010 |00:00:00.01 |      33 |       |       |          |
|* 12 |      HASH JOIN                    |                       |      1 |  98000 |  30010 |00:00:00.01 |      33 |  5444K|  5444K| 4385K (0)|
|  13 |       JOIN FILTER CREATE          | :BF0001               |      1 |     49 |     49 |00:00:00.01 |       6 |       |       |          |
|* 14 |        TABLE ACCESS STORAGE FULL  | ESTADOS_RESERVACIONES |      1 |     49 |     49 |00:00:00.01 |       6 |       |       |          |
|  15 |       JOIN FILTER USE             | :BF0000               |      1 |    100K|  37358 |00:00:00.01 |      27 |       |       |          |
|  16 |        JOIN FILTER USE            | :BF0001               |      1 |    100K|  37358 |00:00:00.01 |      27 |       |       |          |
|* 17 |         TABLE ACCESS STORAGE FULL | PERF_RESERVACIONES    |      1 |    100K|  37358 |00:00:00.01 |      27 |       |       |          |
------------------------------------------------------------------------------------------------------------------------------------------------

Predicate Information (identified by operation id):
---------------------------------------------------

   2 - filter(CASE  WHEN "R"."RESERVA_ID" IS NOT NULL THEN 1 ELSE 0 END =0)
   3 - access("R"."BLOQUE_DISPONIBILIDAD_ID"="B"."BLOQUE_ID")
   5 - access("L"."LOCALIDAD_ID"="B"."LOCALIDAD_ID")
   9 - access("D"."SLUG"=:B1)
  10 - storage(("D"."DOMINIO_ID"="B"."DOMINIO_ID" AND "B"."ACTIVO"=1 AND "B"."FECHA_INICIO">CAST(SYSDATE@! AS TIMESTAMP)))
       filter(("D"."DOMINIO_ID"="B"."DOMINIO_ID" AND "B"."ACTIVO"=1 AND "B"."FECHA_INICIO">CAST(SYSDATE@! AS TIMESTAMP)))
  12 - access("ER2"."ESTADO_RESERVACION_ID"="R0"."ESTADO_RESERVACION_ID")
  14 - storage("ER2"."NOMBRE"<>'cancelada')
       filter("ER2"."NOMBRE"<>'cancelada')
  17 - storage(SYS_OP_BLOOM_FILTER_LIST(SYS_OP_BLOOM_FILTER(:BF0001,"R0"."ESTADO_RESERVACION_ID"),SYS_OP_BLOOM_FILTER(:BF0000,"R0"."BLOQ
              UE_DISPONIBILIDAD_ID")))
       filter(SYS_OP_BLOOM_FILTER_LIST(SYS_OP_BLOOM_FILTER(:BF0001,"R0"."ESTADO_RESERVACION_ID"),SYS_OP_BLOOM_FILTER(:BF0000,"R0"."BLOQU
              E_DISPONIBILIDAD_ID")))

--- Q1_REESCRITA_DESPUES

VARIANTE                   EJEC    LECTURAS_LOGICAS_POR_EJEC    MS_POR_EJEC    CPU_MS_POR_EJEC    FILAS    PLAN_HASH_VALUE
_______________________ _______ ____________________________ ______________ __________________ ________ __________________
Q1_REESCRITA_DESPUES         20                           69           5.71               5.71      400         2772074859

PLAN_TABLE_OUTPUT
___________________________________________________________________________________________________________________________________________________
SQL_ID  81yx17rwacwd8, child number 0
-------------------------------------
SELECT /*+ GATHER_PLAN_STATISTICS NO_RESULT_CACHE */
'Q1_REESCRITA_DESPUES' AS ETIQUETA, B.BLOQUE_ID, B.FECHA_DE_BLOQUE,
B.FECHA_INICIO, B.FECHA_FINAL, 0 AS RESERVADO, B.LOCALIDAD_ID, L.NOMBRE
AS LOCALIDAD_NOMBRE FROM CITARI.PERF_BLOQUES B JOIN CITARI.LOCALIDADES
L ON L.LOCALIDAD_ID = B.LOCALIDAD_ID JOIN CITARI.DOMINIOS D ON
D.DOMINIO_ID = B.DOMINIO_ID WHERE D.SLUG = :B1 AND B.ACTIVO = 1 AND
B.FECHA_INICIO > CAST(SYSDATE AS TIMESTAMP) AND NOT EXISTS (SELECT 1
FROM CITARI.PERF_RESERVACIONES R JOIN CITARI.ESTADOS_RESERVACIONES ER
ON ER.ESTADO_RESERVACION_ID = R.ESTADO_RESERVACION_ID WHERE
R.BLOQUE_DISPONIBILIDAD_ID = B.BLOQUE_ID AND ER.NOMBRE <> 'cancelada')
ORDER BY B.FECHA_DE_BLOQUE, B.FECHA_INICIO

Plan hash value: 2772074859

------------------------------------------------------------------------------------------------------------------------------------------------
| Id  | Operation                         | Name                  | Starts | E-Rows | A-Rows |   A-Time   | Buffers |  OMem |  1Mem | Used-Mem |
------------------------------------------------------------------------------------------------------------------------------------------------
|   0 | SELECT STATEMENT                  |                       |      1 |        |    400 |00:00:00.01 |      68 |       |       |          |
|   1 |  SORT ORDER BY                    |                       |      1 |      9 |    400 |00:00:00.01 |      68 | 48128 | 48128 |43008  (0)|
|*  2 |   HASH JOIN                       |                       |      1 |      9 |    400 |00:00:00.01 |      68 |  2486K|  2486K|  730K (0)|
|   3 |    JOIN FILTER CREATE             | :BF0000               |      1 |      9 |    400 |00:00:00.01 |      62 |       |       |          |
|*  4 |     HASH JOIN ANTI                |                       |      1 |      9 |    400 |00:00:00.01 |      62 |  2534K|  2534K| 4497K (0)|
|   5 |      JOIN FILTER CREATE           | :BF0001               |      1 |    903 |   1000 |00:00:00.01 |      29 |       |       |          |
|   6 |       NESTED LOOPS                |                       |      1 |    903 |   1000 |00:00:00.01 |      29 |       |       |          |
|   7 |        TABLE ACCESS BY INDEX ROWID| DOMINIOS              |      1 |      1 |      1 |00:00:00.01 |       2 |       |       |          |
|*  8 |         INDEX UNIQUE SCAN         | UQ_DOMINIOS_SLUG      |      1 |      1 |      1 |00:00:00.01 |       1 |  1028K|  1028K|          |
|*  9 |        TABLE ACCESS STORAGE FULL  | PERF_BLOQUES          |      1 |    903 |   1000 |00:00:00.01 |      27 |       |       |          |
|  10 |      VIEW                         | VW_SQ_1               |      1 |  98000 |  30010 |00:00:00.01 |      33 |       |       |          |
|* 11 |       HASH JOIN                   |                       |      1 |  98000 |  30010 |00:00:00.01 |      33 |  5444K|  5444K| 4385K (0)|
|  12 |        JOIN FILTER CREATE         | :BF0002               |      1 |     49 |     49 |00:00:00.01 |       6 |       |       |          |
|* 13 |         TABLE ACCESS STORAGE FULL | ESTADOS_RESERVACIONES |      1 |     49 |     49 |00:00:00.01 |       6 |       |       |          |
|  14 |        JOIN FILTER USE            | :BF0001               |      1 |    100K|  37358 |00:00:00.01 |      27 |       |       |          |
|  15 |         JOIN FILTER USE           | :BF0002               |      1 |    100K|  37358 |00:00:00.01 |      27 |       |       |          |
|* 16 |          TABLE ACCESS STORAGE FULL| PERF_RESERVACIONES    |      1 |    100K|  37358 |00:00:00.01 |      27 |       |       |          |
|  17 |    JOIN FILTER USE                | :BF0000               |      1 |     50 |     50 |00:00:00.01 |       6 |       |       |          |
|* 18 |     TABLE ACCESS STORAGE FULL     | LOCALIDADES           |      1 |     50 |     50 |00:00:00.01 |       6 |       |       |          |
------------------------------------------------------------------------------------------------------------------------------------------------

Predicate Information (identified by operation id):
---------------------------------------------------

   2 - access("L"."LOCALIDAD_ID"="B"."LOCALIDAD_ID")
   4 - access("ITEM_1"="B"."BLOQUE_ID")
   8 - access("D"."SLUG"=:B1)
   9 - storage(("D"."DOMINIO_ID"="B"."DOMINIO_ID" AND "B"."ACTIVO"=1 AND "B"."FECHA_INICIO">CAST(SYSDATE@! AS TIMESTAMP)))
       filter(("D"."DOMINIO_ID"="B"."DOMINIO_ID" AND "B"."ACTIVO"=1 AND "B"."FECHA_INICIO">CAST(SYSDATE@! AS TIMESTAMP)))
  11 - access("ER"."ESTADO_RESERVACION_ID"="R"."ESTADO_RESERVACION_ID")
  13 - storage("ER"."NOMBRE"<>'cancelada')
       filter("ER"."NOMBRE"<>'cancelada')
  16 - storage(SYS_OP_BLOOM_FILTER_LIST(SYS_OP_BLOOM_FILTER(:BF0002,"R"."ESTADO_RESERVACION_ID"),SYS_OP_BLOOM_FILTER(:BF0001,"R"."BLOQUE
              _DISPONIBILIDAD_ID")))
       filter(SYS_OP_BLOOM_FILTER_LIST(SYS_OP_BLOOM_FILTER(:BF0002,"R"."ESTADO_RESERVACION_ID"),SYS_OP_BLOOM_FILTER(:BF0001,"R"."BLOQUE_
              DISPONIBILIDAD_ID")))
  18 - storage(SYS_OP_BLOOM_FILTER(:BF0000,"L"."LOCALIDAD_ID"))
       filter(SYS_OP_BLOOM_FILTER(:BF0000,"L"."LOCALIDAD_ID"))

--- Q2_ORIGINAL_DESPUES

VARIANTE                  EJEC    LECTURAS_LOGICAS_POR_EJEC    MS_POR_EJEC    CPU_MS_POR_EJEC    FILAS    PLAN_HASH_VALUE
______________________ _______ ____________________________ ______________ __________________ ________ __________________
Q2_ORIGINAL_DESPUES         20                           67           1.04               1.05       20         1462564861

PLAN_TABLE_OUTPUT
________________________________________________________________________________________________________________________________________________________________
SQL_ID  7vwf7ynkjj6bq, child number 0
-------------------------------------
SELECT /*+ GATHER_PLAN_STATISTICS NO_RESULT_CACHE */
'Q2_ORIGINAL_DESPUES' AS ETIQUETA, V.RESERVA_ID, V.DOMINIO_ID,
V.LOCALIDAD_ID, V.SERVICIO_ID, V.LOCALIDAD_NOMBRE, V.CLIENTE_NOMBRE,
V.SERVICIO_NOMBRE, V.FECHA_INICIO, V.FECHA_FINAL, V.ESTADO,
V.NOTA_CLIENTE, V.CREADO_EN FROM CITARI.PERF_V_DETALLE_RESERVACIONES V
WHERE V.DOMINIO_ID = :B1 AND V.ESTADO = 'confirmada' ORDER BY
V.FECHA_INICIO DESC, V.RESERVA_ID DESC OFFSET 0 ROWS FETCH NEXT 20 ROWS
ONLY

Plan hash value: 1462564861

-------------------------------------------------------------------------------------------------------------------------------------------------------------
| Id  | Operation                            | Name                            | Starts | E-Rows | A-Rows |   A-Time   | Buffers |  OMem |  1Mem | Used-Mem |
-------------------------------------------------------------------------------------------------------------------------------------------------------------
|   0 | SELECT STATEMENT                     |                                 |      1 |        |     20 |00:00:00.01 |      66 |       |       |          |
|   1 |  SORT ORDER BY                       |                                 |      1 |     20 |     20 |00:00:00.01 |      66 |  6144 |  6144 | 6144  (0)|
|*  2 |   VIEW                               |                                 |      1 |     20 |     20 |00:00:00.01 |      66 |       |       |          |
|*  3 |    WINDOW NOSORT STOPKEY             |                                 |      1 |     20 |     20 |00:00:00.01 |      66 | 73728 | 73728 |          |
|   4 |     NESTED LOOPS OUTER               |                                 |      1 |     20 |     20 |00:00:00.01 |      66 |       |       |          |
|   5 |      NESTED LOOPS                    |                                 |      1 |     20 |     20 |00:00:00.01 |      26 |       |       |          |
|   6 |       NESTED LOOPS                   |                                 |      1 |     40 |     20 |00:00:00.01 |      21 |       |       |          |
|   7 |        NESTED LOOPS                  |                                 |      1 |     40 |     20 |00:00:00.01 |      16 |       |       |          |
|   8 |         NESTED LOOPS                 |                                 |      1 |   1000 |     20 |00:00:00.01 |      11 |       |       |          |
|   9 |          NESTED LOOPS                |                                 |      1 |      1 |      1 |00:00:00.01 |       3 |       |       |          |
|  10 |           TABLE ACCESS BY INDEX ROWID| ESTADOS_RESERVACIONES           |      1 |      1 |      1 |00:00:00.01 |       2 |       |       |          |
|* 11 |            INDEX UNIQUE SCAN         | UQ_ESTADOS_RESERVACIONES_NOMBRE |      1 |      1 |      1 |00:00:00.01 |       1 |  1028K|  1028K|          |
|* 12 |           INDEX UNIQUE SCAN          | PK_DOMINIOS                     |      1 |      1 |      1 |00:00:00.01 |       1 |  1028K|  1028K|          |
|* 13 |          TABLE ACCESS BY INDEX ROWID | PERF_RESERVACIONES              |      1 |     20 |     20 |00:00:00.01 |       8 |       |       |          |
|* 14 |           INDEX RANGE SCAN           | IX_PERF_RESERV_DOM_FECHA        |      1 |   1000 |     20 |00:00:00.01 |       3 |  1028K|  1028K|          |
|  15 |         TABLE ACCESS BY INDEX ROWID  | LOCALIDADES                     |     20 |      1 |     20 |00:00:00.01 |       5 |       |       |          |
|* 16 |          INDEX UNIQUE SCAN           | PK_LOCALIDADES                  |     20 |      1 |     20 |00:00:00.01 |       4 |  1028K|  1028K|          |
|  17 |        TABLE ACCESS BY INDEX ROWID   | SERVICIOS                       |     20 |      1 |     20 |00:00:00.01 |       5 |       |       |          |
|* 18 |         INDEX UNIQUE SCAN            | PK_SERVICIOS                    |     20 |      1 |     20 |00:00:00.01 |       4 |  1028K|  1028K|          |
|  19 |       TABLE ACCESS BY INDEX ROWID    | CLIENTES                        |     20 |      1 |     20 |00:00:00.01 |       5 |       |       |          |
|* 20 |        INDEX UNIQUE SCAN             | PK_CLIENTES                     |     20 |      1 |     20 |00:00:00.01 |       4 |  1028K|  1028K|          |
|  21 |      VIEW                            | VW_LAT_163BE100                 |     20 |      1 |     20 |00:00:00.01 |      40 |       |       |          |
|  22 |       VIEW                           | VW_LAT_7C006CC6                 |     20 |      1 |     20 |00:00:00.01 |      40 |       |       |          |
|* 23 |        COUNT STOPKEY                 |                                 |     20 |        |     20 |00:00:00.01 |      40 |       |       |          |
|  24 |         VIEW                         |                                 |     20 |      1 |     20 |00:00:00.01 |      40 |       |       |          |
|* 25 |          SORT ORDER BY STOPKEY       |                                 |     20 |      1 |     20 |00:00:00.01 |      40 |  2048 |  2048 | 2048  (0)|
|  26 |           TABLE ACCESS BY INDEX ROWID| CLIENTES_CORREOS                |     20 |      1 |     20 |00:00:00.01 |      40 |       |       |          |
|  27 |            SORT CLUSTER BY ROWID     |                                 |     20 |      1 |     20 |00:00:00.01 |      20 |  2048 |  2048 | 2048  (0)|
|* 28 |             INDEX RANGE SCAN         | IX_CLIENTES_CORREOS_CLIENTE_ID  |     20 |      1 |     20 |00:00:00.01 |      20 |  1028K|  1028K|          |
-------------------------------------------------------------------------------------------------------------------------------------------------------------

Predicate Information (identified by operation id):
---------------------------------------------------

   2 - filter(("from$_subquery$_002"."rowlimit_$$_rownumber"<=20 AND "from$_subquery$_002"."rowlimit_$$_rownumber">0))
   3 - filter(ROW_NUMBER() OVER ( ORDER BY "R"."SYS_NC00012$","R"."SYS_NC00013$")<=20)
  11 - access("ER"."NOMBRE"='confirmada')
  12 - access("D"."DOMINIO_ID"=:B1)
  13 - filter("ER"."ESTADO_RESERVACION_ID"="R"."ESTADO_RESERVACION_ID")
  14 - access("R"."DOMINIO_ID"=:B1)
  16 - access("L"."LOCALIDAD_ID"="R"."LOCALIDAD_ID")
  18 - access("S"."SERVICIO_ID"="R"."SERVICIO_ID")
  20 - access("C"."CLIENTE_ID"="R"."CLIENTE_ID")
  23 - filter(ROWNUM<=1)
  25 - filter(ROWNUM<=1)
  28 - access("CC"."CLIENTE_ID"="C"."CLIENTE_ID")

```

## 6. Resumen de la medición real (sección 5)

Cada variante se ejecutó 20 veces con `NO_RESULT_CACHE` y `result_cache_mode = MANUAL` (ADB activa la caché de resultados y falsearía los tiempos). Lecturas lógicas y milisegundos son promedios por ejecución tomados de `V$SQL`.

| Consulta | Estado | Plan hash | Lecturas lógicas | ms por ejecución | Filas |
|---|---|---|---|---|---|
| 1. Bloques libres (vista `v_estado_disponibilidad`) | Antes (sin índice nuevo) | 1803156475 | 84 | 6,15 | 400 |
| 1. Bloques libres | Después (índice nuevo visible) | 1803156475 | 78 | 6,04 | 400 |
| 1. Bloques libres reescrita con `NOT EXISTS` | Antes | 2772074859 | 69 | 5,71 | 400 |
| 1. Bloques libres reescrita con `NOT EXISTS` | Después | 2772074859 | 69 | 5,71 | 400 |
| 2. Listado `/bookings` (vista `v_detalle_reservaciones`) | Antes (sin índice nuevo) | 1019817698 | 4.053 | 14,82 | 20 |
| 2. Listado `/bookings` | Después (índice nuevo visible) | 1462564861 | 67 | 1,04 | 20 |

Lectura de los resultados:

- Consulta 2: el plan antes lee 2.000 reservaciones del dominio (Id 15), ordena todas (`WINDOW SORT PUSHED RANK`, Id 2) y solo entonces se queda con 20; además ejecuta 2.000 veces la subconsulta lateral del correo (`OUTER APPLY`, Ids 18 a 26: 4.000 buffers). Con `ix_perf_reserv_dom_fecha` el plan cambia a `INDEX RANGE SCAN` seguido de `WINDOW NOSORT STOPKEY`: las filas llegan ya ordenadas, se detiene a las 20 y la subconsulta lateral corre 20 veces, no 2.000. Mejora: 4.053 a 67 lecturas lógicas (60 veces menos) y 14,82 a 1,04 ms (14 veces menos).
- Consulta 1: el optimizador no usa el índice nuevo (mismo plan hash antes y después) porque con 100.000 filas la lectura completa de `PERF_BLOQUES` en Exadata cuesta 27 buffers y 6 ms; las diferencias 84 contra 78 son ruido de caché. La reescritura con `NOT EXISTS` baja de 84 a 69 lecturas (18 %) y de 6,15 a 5,71 ms (7 %), una mejora que no justifica cambiar el código de la API. Resultado: la consulta 1 no es un problema a este volumen y no se recomienda ningún cambio; el índice `ix_perf_bloques_dom_act_fecha` no aporta y no se llevaría a las tablas reales.
- El plan estimado de la consulta 2 en 042 (hash 3323599549) difiere del plan real de 043 (1019817698) porque `EXPLAIN PLAN` no hace *bind peeking* y la sentencia de 043 corre dentro de PL/SQL con `NO_RESULT_CACHE`; la forma del plan (ordenar todo antes, `WINDOW NOSORT STOPKEY` después) es la misma.
- Las copias `PERF_*` ocupan 28,5 MB en total (tablas 0,25 MB cada una y 12 índices entre 2 y 4 MB). La cifra baja de las tablas está verificada: Autonomous Database crea las tablas con Hybrid Columnar Compression por defecto (`USER_TABLES.COMPRESS_FOR = 'QUERY HIGH ROW LEVEL LOCKING'`), y 100.000 filas ocupan 29 bloques (0,23 MB); las 24 tablas reales tienen la misma compresión. Los índices B-tree no se comprimen así, por eso concentran casi todo el espacio. Es un dato útil para el plan de capacidad: en ADB el crecimiento de los índices pesa más que el de las tablas. Se dejan en el esquema CITARI y P4 debe excluirlas de la exportación (prefijo `PERF_`). No hay índices nuevos sobre las 24 tablas reales; `USER_IND_COLUMNS` confirma que `reservaciones` ya tenía índices solo de una columna (`dominio_id`, `cliente_id`, etc.) y ninguno sobre `(dominio_id, fecha_inicio)`, por lo que el índice compuesto de la consulta 2 no duplica ninguno.

## 7. Pendiente en consola (hacer el equipo)

Son pasos que requieren la consola de OCI o SQL Developer y no se pudieron ejecutar desde el entorno de trabajo. Cada captura se guarda en `docs/oracle/evidencias/final/capturas/` y se referencia en el informe.

- [ ] **Performance Hub** (consola de OCI, Oracle Database, Autonomous Database, `citarioracle`, Performance Hub). Elegir el rango de 1 hora que incluya la ejecución de 043. Captura 1: pestaña *Resumen* con la gráfica de sesiones activas por clase de espera (`[Figura 1: Performance Hub, actividad durante la medición]`). Captura 2: pestaña *SQL*, ordenar por *Lecturas lógicas* y mostrar la sentencia de `PERF_V_DETALLE_RESERVACIONES`, con su plan (`[Figura 2: Performance Hub, SQL con más lecturas lógicas]`).
- [ ] **Database Actions** (Database Actions, SQL, conectado como CITARI). Pegar la consulta 2, usar el botón de plan de ejecución (`[Figura 3: plan de ejecución de la consulta 2 antes]`), crear `ix_perf_reserv_dom_fecha` si se quiere repetir y volver a capturar (`[Figura 4: plan después]`). Además, Database Actions, Monitoreo de base de datos: captura de la vista de sesiones (`[Figura 5: sesiones desde Database Actions]`).
- [ ] **SQL Developer, Autotrace**. Conectar como CITARI con el wallet. Abrir la consulta 2 sobre `perf_v_detalle_reservaciones`, F10 (plan estimado) y F6 (Autotrace). CITARI no tiene `SELECT` sobre `V$MYSTAT`/`V$STATNAME`, por lo que Autotrace avisará; si se quiere el panel de estadísticas hay que pedirle al administrador el `GRANT SELECT ON sys.v_$mystat, sys.v_$statname TO citari` (decisión del equipo, no aplicado aquí). Alternativa que sí funciona: conectar el mismo SQL Developer como ADMIN y consultar `citari.perf_v_detalle_reservaciones`. Capturas: `[Figura 6: Autotrace de la consulta 2 antes]` y `[Figura 7: Autotrace después]`.
- [ ] **SQL Developer, monitor de sesiones** (Herramientas, Monitor de sesiones, como ADMIN). Captura de sesiones activas e inactivas (`[Figura 8: monitor de sesiones]`).
- [ ] **Métricas y alarmas de OCI** (Monitoreo, Explorador de métricas, espacio de nombres `oci_autonomous_database`). Captura de `CpuUtilization` y `StorageUtilization` de los últimos 7 días (`[Figura 9: métricas de CPU y almacenamiento]`). Crear, si el rol lo permite, las alarmas del plan (Tabla 2 del informe): `CpuUtilization > 80 %` durante 15 minutos, `StorageUtilization > 70 %` y `ExecutionsPerSecond` si se desea; captura de la lista de alarmas (`[Figura 10: alarmas configuradas]`).
- [ ] **Pregunta al profesor**: si se acepta Performance Hub, Database Actions y SQL Developer en lugar de Enterprise Manager (que no se ofrece en Autonomous Database). Anotar su respuesta en la sección 3 del informe.
