# Evidencias P4: respaldos y recuperacion (Data Pump)

Fecha de ejecucion: 2026-12-08 (reloj del servidor ADB, instancia citarioracle). Salidas reales de `make adb-sql`.

## 1. Exportacion logica del esquema CITARI (database/oracle/05-respaldos-mv/052-exportar-datapump.sql, como ADMIN)

Hallazgo: la primera corrida emitio `ORA-39173: Encrypted data has been stored unencrypted in dump file set` porque el esquema contiene CLIENTES_DATOS_SENSIBLES (columnas cifradas por P2). Se agrego `ENCRYPTION=ALL` con `ENCRYPTION_MODE=TRANSPARENT` (llave maestra de la base, sin contrasena en el repo) y la advertencia desaparecio. La salida siguiente es la de la corrida corregida.

```
[adb] 05-respaldos-mv/052-exportar-datapump.sql como ADMIN
=== 1. Conteo de filas de CITARI al momento del respaldo (total esperado 1.500 en las 24 tablas)

TABLE_NAME                         NUM_ROWS
_______________________________ ___________
BLOQUES_DE_DISPONIBILIDAD               150
CATEGORIAS_SERVICIOS                     50
CLIENTES                                 50
CLIENTES_CORREOS                         50
CLIENTES_DATOS_SENSIBLES
CLIENTES_TELEFONOS                       50
CODIGOS_DE_RASTREOS                     150
DIRECCIONES                              50
DOMINIOS                                 50
DOMINIOS_CORREOS                         50
DOMINIOS_TELEFONOS                       50
DUENOS_DE_DOMINIOS                       50
DUENOS_DE_DOMINIOS_CORREOS               50
DUENOS_DE_DOMINIOS_TELEFONOS             50
ESTADOS_DOMINIOS                         50
ESTADOS_RESERVACIONES                    50
HORARIOS                                 50
LOCALIDADES                              50
LOCALIDADES_TELEFONOS                    50
REGISTROS                                50
RESERVACIONES                           150
SERVICIOS                                50
SUPERADMINS                              50
SUPERADMINS_CORREOS                      50
TIPOS_NEGOCIOS                           50

25 rows selected.

Elapsed: 00:00:00.208
=== 2. Exportacion SCHEMA de CITARI (excluye PERF_*)
Trabajo P4_EXP_20261208050232 terminado con estado: COMPLETED


PL/SQL procedure successfully completed.

Elapsed: 00:01:10.798
=== 3. Archivos generados en DATA_PUMP_DIR

OBJECT_NAME                 BYTES MODIFICADO
______________________ __________ ______________________
citari_20261208.dmp       2289664 2026-12-08 05:03:39
citari_20261208.log          4262 2026-12-08 05:03:42

Elapsed: 00:00:00.192
=== 4. Bitacora del trabajo (lineas con objetos exportados y resumen)
. . exported "CITARI"."REGISTROS"                         15.7 KB      50 rows
. . exported "CITARI"."DOMINIOS"                          17.8 KB      50 rows
. . exported "CITARI"."SERVICIOS"                         16.6 KB      50 rows
. . exported "CITARI"."RESERVACIONES"                       27 KB     150 rows
. . exported "CITARI"."BLOQUES_DE_DISPONIBILIDAD"         18.4 KB     150 rows
. . exported "CITARI"."DUENOS_DE_DOMINIOS"                14.7 KB      50 rows
. . exported "CITARI"."CODIGOS_DE_RASTREOS"               14.9 KB     150 rows
. . exported "CITARI"."MV_RESERVAS_DOMINIO_ESTADO_MES"    15.9 KB     150 rows
. . exported "CITARI"."SUPERADMINS"                       14.2 KB      50 rows
. . exported "CITARI"."CLIENTES"                          11.9 KB      50 rows
. . exported "CITARI"."CATEGORIAS_SERVICIOS"              11.6 KB      50 rows
. . exported "CITARI"."LOCALIDADES"                       11.3 KB      50 rows
. . exported "CITARI"."ESTADOS_RESERVACIONES"               10 KB      50 rows
. . exported "CITARI"."HORARIOS"                          10.5 KB      50 rows
. . exported "CITARI"."ESTADOS_DOMINIOS"                   9.4 KB      50 rows
. . exported "CITARI"."DIRECCIONES"                        9.4 KB      50 rows
. . exported "CITARI"."TIPOS_NEGOCIOS"                     8.9 KB      50 rows
. . exported "CITARI"."MV_SERVICIOS_MAS_RESERVADOS"        8.2 KB      50 rows
. . exported "CITARI"."SUPERADMINS_CORREOS"                7.9 KB      50 rows
. . exported "CITARI"."DUENOS_DE_DOMINIOS_CORREOS"         7.8 KB      50 rows
. . exported "CITARI"."CLIENTES_CORREOS"                   7.8 KB      50 rows
. . exported "CITARI"."DOMINIOS_CORREOS"                   7.6 KB      50 rows
. . exported "CITARI"."CLIENTES_TELEFONOS"                 7.1 KB      50 rows
. . exported "CITARI"."DOMINIOS_TELEFONOS"                 7.1 KB      50 rows
. . exported "CITARI"."DUENOS_DE_DOMINIOS_TELEFONOS"       7.1 KB      50 rows
. . exported "CITARI"."LOCALIDADES_TELEFONOS"              7.1 KB      50 rows
. . exported "CITARI"."CLIENTES_DATOS_SENSIBLES"           8.6 KB      50 rows
Dump file set for ADMIN.P4_EXP_20261208050232 is:
  /u03/dbfs/61E7343163500233E06367E0000A7BB3/data/dpdump/citari_20261208.dmp
Job "ADMIN"."P4_EXP_20261208050232" successfully completed at Tue Dec 8 05:03:40 2026 elapsed 0 00:01:05


PL/SQL procedure successfully completed.

Elapsed: 00:00:00.423
```

## 2. Restauracion en CITARI_RESTORE, conteos, perdida simulada y recuperacion (053-restaurar-datapump.sql, como ADMIN)

```
[adb] 05-respaldos-mv/053-restaurar-datapump.sql como ADMIN
=== 1. Dump mas reciente en DATA_PUMP_DIR

OBJECT_NAME                 BYTES MODIFICADO
______________________ __________ ______________________
citari_20261208.dmp       2289664 2026-12-08 05:03:39

=== 2. Esquema destino CITARI_RESTORE (sin contrasena: NO AUTHENTICATION, y cuenta bloqueada al final)

PL/SQL procedure successfully completed.

=== 3. Import SCHEMA con REMAP_SCHEMA CITARI -> CITARI_RESTORE (sin grants a otros usuarios)
Dump: citari_20261208.dmp | trabajo P4_IMP_20261208050612 terminado con estado: COMPLETED


PL/SQL procedure successfully completed.

=== 4. Bloqueo de la cuenta de restauracion

User CITARI_RESTORE altered.


USERNAME          ACCOUNT_STATUS    AUTHENTICATION_TYPE
_________________ _________________ ______________________
CITARI            OPEN              PASSWORD
CITARI_RESTORE    LOCKED            NONE

=== 5. Conteo por tabla: CITARI (original) vs CITARI_RESTORE (excluye PERF_* de P3; MV_* y CLIENTES_DATOS_SENSIBLES si existen)
TABLA                               CITARI  RESTORE  OK
BLOQUES_DE_DISPONIBILIDAD              150      150  si
CATEGORIAS_SERVICIOS                    50       50  si
CLIENTES                                50       50  si
CLIENTES_CORREOS                        50       50  si
CLIENTES_DATOS_SENSIBLES                50       50  si
CLIENTES_TELEFONOS                      50       50  si
CODIGOS_DE_RASTREOS                    150      150  si
DIRECCIONES                             50       50  si
DOMINIOS                                50       50  si
DOMINIOS_CORREOS                        50       50  si
DOMINIOS_TELEFONOS                      50       50  si
DUENOS_DE_DOMINIOS                      50       50  si
DUENOS_DE_DOMINIOS_CORREOS              50       50  si
DUENOS_DE_DOMINIOS_TELEFONOS            50       50  si
ESTADOS_DOMINIOS                        50       50  si
ESTADOS_RESERVACIONES                   50       50  si
HORARIOS                                50       50  si
LOCALIDADES                             50       50  si
LOCALIDADES_TELEFONOS                   50       50  si
MV_RESERVAS_DOMINIO_ESTADO_MES         150      150  si
MV_SERVICIOS_MAS_RESERVADOS             50       50  si
REGISTROS                               50       50  si
RESERVACIONES                          150      150  si
SERVICIOS                               50       50  si
SUPERADMINS                             50       50  si
SUPERADMINS_CORREOS                     50       50  si
TIPOS_NEGOCIOS                          50       50  si
(el total incluye 200 filas de las 2 MV de 051 y 50 de CLIENTES_DATOS_SENSIBLES (P2); las 24 tablas base de api-dev suman 1.500)
TOTAL                                 1750     1750  tablas con diferencia: 0


PL/SQL procedure successfully completed.

=== 6. Simulacion de perdida: se borran 100 de 150 filas de CODIGOS_DE_RASTREOS, solo en CITARI_RESTORE

PASO                    FILAS
____________________ ________
antes del borrado         150


100 rows deleted.


Commit complete.


PASO                  FILAS
__________________ ________
tras la perdida          50

=== 7. Recuperacion: re-import SOLO de esa tabla con TABLE_EXISTS_ACTION=REPLACE desde el dump
Trabajo P4_IMPT_20261208050634 terminado con estado: COMPLETED


PL/SQL procedure successfully completed.


PASO                       FILAS_RESTORE    FILAS_CITARI    FILAS_DISTINTAS
_______________________ ________________ _______________ __________________
tras la recuperacion                 150             150                  0

=== 8. Estado final: cuenta bloqueada, CITARI intacta

USERNAME          ACCOUNT_STATUS
_________________ _________________
CITARI_RESTORE    LOCKED


DATO                                                   FILAS
___________________________________________________ ________
CITARI.codigos_de_rastreos (original, sin tocar)         150
```

Lectura: las 27 tablas del dump (24 base + CLIENTES_DATOS_SENSIBLES de P2 + 2 tablas contenedoras de las MV de P4) coinciden fila a fila entre CITARI y CITARI_RESTORE (0 diferencias). Las 24 tablas base suman 1.500 filas. La cuenta CITARI_RESTORE queda LOCKED, sin autenticacion. Las tablas PERF_ de P3 no entran al dump (filtro NAME_EXPR).

## 3. Pendiente en consola (hacer el equipo)

Marcar cada paso al completarlo y pegar la captura en el lugar indicado.

- [ ] **Configuracion real de respaldos automaticos.** Consola OCI > Oracle Database > Autonomous Database > citarioracle > pestana Backups (o Detalles > Backup). Copiar frecuencia, ventana, retencion (dias) y ultimo respaldo exitoso a la tabla del plan (marcas "[valor de la consola]"). [Figura: lista de backups automaticos con fechas]
- [ ] **Conteo previo.** En SQL Developer Web (Database actions) como CITARI: `SELECT table_name, num_rows FROM user_tables ORDER BY table_name;` y `SELECT COUNT(*) FROM reservaciones;` (esperado 150; 1.500 filas en las 24 tablas base). [Figura: conteo previo]
- [ ] **Respaldo manual.** Consola > citarioracle > More actions > Create manual backup. Nombre `manual-final-<fecha>`, esperar estado Active. Requiere un bucket de Object Storage configurado para respaldos manuales. [Figura: respaldo manual en estado Active]
- [ ] **Clon a un punto en el tiempo (nunca restaurar sobre la base real).** Consola > citarioracle > More actions > Create clone > Full clone > "Clone from backup" (elegir el manual) o "Point in time" (elegir un instante posterior al conteo previo). Nombre `citarioracle-clon`, mismo tipo de carga (ATP), contrasena de ADMIN nueva. Anotar la hora de inicio y de fin para medir el RTO. [Figura: clon en estado Available + duracion]
- [ ] **Conteo en el clon.** Conectarse al clon (SQL Developer Web) y repetir los conteos: deben ser iguales al conteo previo. [Figura: conteo en el clon]
- [ ] **Perdida y verificacion en el clon (no en la base real).** En el clon: `DELETE FROM codigos_de_rastreos WHERE ROWNUM <= 100; COMMIT;` contar (50), y comparar con el conteo de la base real (150): demuestra que el clon es independiente. [Figura: conteo tras la perdida en el clon]
- [ ] **Limpieza del clon.** Terminar el clon al finalizar para no consumir ECPU. [Figura: clon terminado]
- [ ] **Cuando la evidencia este copiada al informe**, ejecutar `make adb-sql AS=ADMIN FILE=05-respaldos-mv/059-limpiar-restore.sql` para borrar CITARI_RESTORE y los archivos del directorio.
