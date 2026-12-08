# Evidencias P4: vistas materializadas y desnormalizacion

Fecha de ejecucion: 2026-12-08 (reloj del servidor ADB). Script: database/oracle/05-respaldos-mv/051-vistas-materializadas.sql, ejecutado como CITARI con `make adb-sql`. Salida real de la ultima corrida (el script es re-ejecutable: esta salida corresponde a una segunda ejecucion, que recreo las MV sin errores).

```
[adb] 05-respaldos-mv/051-vistas-materializadas.sql como CITARI
=== 1. Recreacion idempotente

PL/SQL procedure successfully completed.

=== 2. MV 1: reservaciones por dominio, estado y mes (panel de negocio)

Materialized view MV_RESERVAS_DOMINIO_ESTADO_MES created.

=== 3. MV 2: servicios mas reservados por dominio

Materialized view MV_SERVICIOS_MAS_RESERVADOS created.


Index IX_MV_SERV_RES_DOM created.

=== 4. Estado de las MV

MVIEW_NAME                        REFRESH_MODE    REFRESH_METHOD    BUILD_MODE    STALENESS    LAST_REFRESH_TYPE    ULTIMO_REFRESCO
_________________________________ _______________ _________________ _____________ ____________ ____________________ ______________________
MV_P4_DEMO                        DEMAND          COMPLETE          IMMEDIATE     FRESH        COMPLETE             2026-12-08 04:59:33
MV_RESERVAS_DOMINIO_ESTADO_MES    DEMAND          COMPLETE          IMMEDIATE     FRESH        COMPLETE             2026-12-08 04:59:48
MV_SERVICIOS_MAS_RESERVADOS       DEMAND          COMPLETE          IMMEDIATE     FRESH        COMPLETE             2026-12-08 04:59:48


MV                                   FILAS    SUMA_RESERVAS
_________________________________ ________ ________________
mv_reservas_dominio_estado_mes         150              150
mv_servicios_mas_reservados             50              150

=== 5. Equivalencia: la MV debe devolver exactamente lo mismo que la consulta directa (0 filas de diferencia)

   FILAS_DISTINTAS_MV1
______________________
                     0

=== 6. Plan: consulta directa vs MV (MV 2, top 5 servicios del dominio 1)

Explained.


PLAN_TABLE_OUTPUT
_________________________________________________________________________________________________
Plan hash value: 1488915947

----------------------------------------------------------------------------------------------
| Id  | Operation                                | Name                         | Cost (%CPU)|
----------------------------------------------------------------------------------------------
|   0 | SELECT STATEMENT                         |                              |     4  (25)|
|   1 |  RESULT CACHE                            | fwc8jngcjp7abdbu01yf7v848j   |            |
|   2 |   COUNT STOPKEY                          |                              |            |
|   3 |    VIEW                                  |                              |     4  (25)|
|   4 |     SORT ORDER BY STOPKEY                |                              |     4  (25)|
|   5 |      NESTED LOOPS OUTER                  |                              |     3   (0)|
|   6 |       TABLE ACCESS BY INDEX ROWID BATCHED| SERVICIOS                    |     2   (0)|
|   7 |        SORT CLUSTER BY ROWID             |                              |     1   (0)|
|   8 |         INDEX RANGE SCAN                 | IX_SERVICIOS_DOMINIO_ID      |     1   (0)|
|   9 |       VIEW PUSHED PREDICATE              | VW_GBC_6                     |     1   (0)|
|  10 |        SORT GROUP BY                     |                              |     1   (0)|
|  11 |         INDEX RANGE SCAN                 | IX_RESERVACIONES_SERVICIO_ID |     1   (0)|
----------------------------------------------------------------------------------------------

Result Cache Information (identified by operation id):
------------------------------------------------------

   1 -

23 rows selected.


Explained.


PLAN_TABLE_OUTPUT
__________________________________________________________________________________________________
Plan hash value: 811071617

-----------------------------------------------------------------------------------------------
| Id  | Operation                                  | Name                        | Cost (%CPU)|
-----------------------------------------------------------------------------------------------
|   0 | SELECT STATEMENT                           |                             |     2   (0)|
|   1 |  RESULT CACHE                              | 9rpva00zzryf30qbrank95ukj8  |            |
|   2 |   COUNT STOPKEY                            |                             |            |
|   3 |    VIEW                                    |                             |     2   (0)|
|   4 |     SORT ORDER BY STOPKEY                  |                             |     2   (0)|
|   5 |      MAT_VIEW ACCESS BY INDEX ROWID BATCHED| MV_SERVICIOS_MAS_RESERVADOS |     2   (0)|
|   6 |       SORT CLUSTER BY ROWID                |                             |     1   (0)|
|   7 |        INDEX RANGE SCAN DESCENDING         | IX_MV_SERV_RES_DOM          |     1   (0)|
-----------------------------------------------------------------------------------------------

Result Cache Information (identified by operation id):
------------------------------------------------------

   1 -

19 rows selected.

=== 7. Medicion con el mismo metodo: 20000 ejecuciones de cada consulta, tiempo de reloj en centesimas (DBMS_UTILITY.GET_TIME)
A directa: 880 ms | A MV: 360 ms (20000 ejecuciones)
B directa: 200 ms | B MV: 90 ms (20000 ejecuciones)


PL/SQL procedure successfully completed.

=== 8. Refresco: staleness y DBMS_MVIEW.REFRESH sobre una tabla de prueba propia (p4_demo_reservas); las tablas reales no se tocan

PL/SQL procedure successfully completed.


Table P4_DEMO_RESERVAS created.


Materialized view MV_P4_DEMO created.


PASO          TOTAL_EN_MV    TOTAL_EN_TABLA
__________ ______________ _________________
inicial               150               150


10 rows inserted.


Commit complete.


PASO                                         TOTAL_EN_MV    TOTAL_EN_TABLA
_________________________________________ ______________ _________________
tras insertar 10 filas (sin refrescar)               150               160


PL/SQL procedure successfully completed.


PASO                          TOTAL_EN_MV    TOTAL_EN_TABLA
__________________________ ______________ _________________
tras DBMS_MVIEW.REFRESH               160               160


Materialized view MV_P4_DEMO dropped.


Table P4_DEMO_RESERVAS dropped.

=== 8b. Refresco real de las dos MV del sistema

PL/SQL procedure successfully completed.


PL/SQL procedure successfully completed.


MVIEW_NAME                        STALENESS    LAST_REFRESH_TYPE    ULTIMO_REFRESCO
_________________________________ ____________ ____________________ ______________________
MV_RESERVAS_DOMINIO_ESTADO_MES    FRESH        COMPLETE             2026-12-08 04:59:55
MV_SERVICIOS_MAS_RESERVADOS       FRESH        COMPLETE             2026-12-08 04:59:55

=== 9. Vista de ejemplo del contenido (dominio 1)

DOMINIO                ESTADO        MES           TOTAL_RESERVAS
______________________ _____________ __________ _________________
Barbería El Colocho    pendiente     2026-07                    1
Barbería El Colocho    completada    2026-11                    1
Barbería El Colocho    pendiente     2027-01                    1


SERVICIO                      TOTAL_RESERVAS
__________________________ _________________
Corte de cabello hombre                    3
```

Notas de lectura:

- Ambas consultas se midieron con el mismo metodo: 20.000 ejecuciones en un bloque PL/SQL, reloj DBMS_UTILITY.GET_TIME (resolucion de 10 ms), con el hint NO_RESULT_CACHE. Con 150 reservaciones las diferencias son de milisegundos totales; el valor del experimento es la forma del plan (la MV lee un indice sobre 50 filas ya agregadas, en vez de unir y agrupar) y la proporcion (aprox. 2 a 2,4 veces menos tiempo), no el valor absoluto.
- El plan de EXPLAIN PLAN muestra RESULT CACHE en ambas consultas: ADB lo aplica automaticamente. Por eso la medicion usa el hint.
- Antes de crear la MV 1 no se creo ninguna MV LOG: se evaluo y se descarto (ver informe).
- Los resultados cambian de una corrida a otra en milisegundos (la ultima corrida dio A directa 880 ms vs A MV 360 ms; B directa 200 ms vs B MV 90 ms).
