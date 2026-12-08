# Plan de respaldos y recuperación

El plan de respaldos de Citari se organiza en tres niveles que se complementan: los respaldos automáticos que gestiona Autonomous Database (ADB), un respaldo manual que el equipo dispara antes de cambios importantes y una exportación lógica del esquema con Data Pump. Cada nivel cubre un riesgo distinto. Los respaldos automáticos y el clon protegen contra la pérdida de la base completa o un error humano de gran alcance, porque permiten volver a un punto en el tiempo. La exportación lógica protege contra la pérdida de objetos o tablas puntuales y, además, es independiente de la infraestructura de respaldo de la nube, de modo que sirve de segunda opinión sobre el estado de los datos.

## Objetivos de recuperación

Se definen dos objetivos. El objetivo de punto de recuperación (RPO) se fija en un máximo de 24 horas de datos perdidos. La justificación es que Citari es un sistema de reservaciones de baja frecuencia de escritura (decenas de reservaciones al día por dominio) y que cualquier reservación perdida puede recuperarse del correo de confirmación del cliente; además, el nivel más conservador del plan, la exportación lógica, se ejecuta una vez al día. Los respaldos automáticos de ADB permiten restaurar a un instante dentro de su ventana de retención, por lo que en la práctica el RPO real de ese nivel es menor, pero el plan no se compromete a un valor que el equipo no haya medido. El objetivo de tiempo de recuperación (RTO) se fija en un máximo de 4 horas, tiempo suficiente para crear un clon, validar los conteos y redirigir la aplicación, y razonable para un servicio cuya indisponibilidad no pone en riesgo la vida ni dinero de terceros. La exportación lógica del esquema completo se midió en 1 minuto 10 segundos con 1.500 filas en 24 tablas base (la importación a un esquema nuevo no se cronometró por separado); el tiempo del clon debe registrarlo el equipo desde la consola [valor de la consola].

## Qué se respalda, cada cuánto, cuánto se conserva y dónde

| Nivel | Qué cubre | Frecuencia | Retención | Dónde | Responsable |
|---|---|---|---|---|---|
| Respaldos automáticos de ADB | Base completa (datos, esquema, usuarios) | [valor de la consola] | [valor de la consola] | Almacenamiento de respaldos administrado por Oracle, misma región | Oracle (automático) |
| Respaldo manual | Base completa en un instante elegido | A demanda: antes de cada entrega y de cambios de esquema | Hasta que el equipo lo elimine | Bucket de Object Storage del equipo | Equipo (consola) |
| Exportación lógica Data Pump | Esquema CITARI, sin las tablas de prueba PERF_ | Diaria (propuesta) y antes de cada entrega | 7 copias diarias (propuesta) | DATA_PUMP_DIR de la base; copia fuera de la base recomendada a Object Storage | Equipo (script 052) |
| Clon a punto en el tiempo | Copia de prueba de la base | A demanda, para probar restauraciones | Se elimina al terminar la prueba | Instancia ADB temporal | Equipo (consola) |

*Tabla 1. Niveles del plan de respaldos de Citari.*

Como referencia, la documentación de Oracle indica que, en ADB sin Data Guard, los respaldos automáticos son diarios y se conservan por defecto 60 días, con retención configurable entre 1 y 60 días (Oracle, s. f.-a). Estos valores se citan solo como referencia; los valores efectivos de la instancia citarioracle son los de la consola y deben copiarse en la Tabla 1 antes de entregar el informe. [Figura: pantalla de respaldos de citarioracle en la consola de OCI]

## Qué agrega el equipo sobre los respaldos automáticos

Los respaldos automáticos no bastan por tres razones. La primera es que restauran la base completa, de modo que recuperar una sola tabla implica crear un clon y copiar los datos. La segunda es que un respaldo automático no se puede abrir para verificar su contenido sin restaurarlo, mientras que un archivo de Data Pump se puede importar a un esquema aparte y contar sus filas. La tercera es que dependen de una sola infraestructura; un dump copiado a otro bucket reduce ese riesgo.

El equipo agrega, por tanto, la exportación lógica con el paquete DBMS_DATAPUMP (Oracle, s. f.-b). El script 052 exporta el esquema CITARI al directorio DATA_PUMP_DIR en los archivos citari_AAAAMMDD.dmp y citari_AAAAMMDD.log, y excluye las tablas con prefijo PERF_, que son copias de trabajo del análisis de rendimiento y no forman parte del modelo. En la primera corrida la base emitió la advertencia ORA-39173: el esquema contiene una tabla con columnas cifradas (CLIENTES_DATOS_SENSIBLES) y el dump las habría guardado sin cifrar. Se corrigió pidiendo cifrado transparente del archivo con la llave maestra de la base, que no requiere custodiar una contraseña adicional en el repositorio; la segunda corrida terminó sin advertencias y generó un archivo de 2,2 MB.

## Restauración probada

La restauración se ejecutó con el script 053 y nunca sobre CITARI. El dump se importó con REMAP_SCHEMA a un esquema nuevo, CITARI_RESTORE, creado sin contraseña (NO AUTHENTICATION) y con la cuenta bloqueada al terminar, de modo que nadie puede iniciar sesión en él. Luego se contaron las filas de cada tabla en ambos esquemas y se obtuvieron coincidencias exactas en las 27 tablas del dump, entre ellas las 24 tablas base con 1.500 filas en total (Tabla 2).

| Comprobación | Resultado |
|---|---|
| Tablas con conteo distinto entre CITARI y CITARI_RESTORE | 0 de 27 |
| Filas de las 24 tablas base | 1.500 en ambos esquemas |
| CODIGOS_DE_RASTREOS tras borrar 100 filas en CITARI_RESTORE | 50 |
| CODIGOS_DE_RASTREOS tras re-importar la tabla (TABLE_EXISTS_ACTION=REPLACE) | 150; 0 filas distintas respecto de CITARI |
| Estado de la cuenta CITARI_RESTORE | LOCKED |

*Tabla 2. Resultados de la restauración lógica (2026-12-08, evidencia en p4-respaldos.md).*

Para simular una pérdida se borraron 100 de las 150 filas de CODIGOS_DE_RASTREOS únicamente en CITARI_RESTORE. La recuperación se hizo reimportando esa tabla desde el dump con TABLE_EXISTS_ACTION=REPLACE, y no con Flashback Table. Se eligió así porque Flashback depende de que los datos sigan dentro de la retención de deshacer (undo), que es de minutos u horas, y por eso no demuestra que el respaldo sirva; el re-import, en cambio, prueba que el archivo del respaldo contiene la tabla completa y es utilizable meses después. Se eligió una tabla sin tablas hijas para que el reemplazo no choque con claves foráneas. Tras el re-import, la comparación con MINUS entre CITARI y CITARI_RESTORE devolvió cero filas distintas.

## Prueba en la consola: respaldo manual y clon

Lo que requiere la consola de OCI queda como pendiente del equipo y está detallado, paso a paso, en la lista de verificación de la evidencia p4-respaldos.md: copiar la configuración real de los respaldos automáticos, crear un respaldo manual, clonar la base a un punto en el tiempo, contar filas antes y después en el clon y terminar el clon. La restauración se hace siempre sobre un clon, nunca sobre la base real, para no poner en riesgo lo entregado. [Figura: respaldo manual en estado Active] [Figura: clon a punto en el tiempo, estado Available] [Figura: conteo de filas en el clon]

## Límites del plan

La exportación se guarda dentro de la misma base que protege; si la base se pierde, el dump también. Por eso el plan recomienda copiarlo a un bucket de Object Storage, paso que queda fuera de lo ejecutado. El dump contiene los datos sensibles cifrados con la llave de esta base, por lo que solo puede importarse en la misma base o en un clon que conserve la llave. El script 059 elimina CITARI_RESTORE y los archivos del directorio y se ejecuta únicamente cuando la evidencia ya está incorporada al informe.

## Referencias

Oracle. (s. f.-a). *Backup and restore Autonomous Database* [Documentación]. Oracle Help Center. https://docs.oracle.com/en/cloud/paas/autonomous-database/

Oracle. (s. f.-b). *DBMS_DATAPUMP* [Documentación]. Oracle Database PL/SQL Packages and Types Reference. https://docs.oracle.com/en/database/oracle/oracle-database/

*Nota para el equipo: ampliar ambas URL al capítulo exacto (Backup and Restore de ADB Serverless y DBMS_DATAPUMP de la versión usada) al armar el informe final, y verificar con la consola que los valores por defecto citados (diario, 60 días) coinciden con los de la instancia.*
