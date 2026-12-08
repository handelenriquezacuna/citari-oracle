# Vistas materializadas y desnormalización

Una vista materializada almacena el resultado de una consulta y solo se actualiza cuando se le ordena; por eso sirve para reportes que agrupan muchas filas y no necesitan estar al segundo. Citari tiene dos reportes de ese tipo. El primero es el resumen para el panel de un dominio: reservaciones por dominio, estado y mes. El segundo es el ranking de servicios más reservados de cada dominio. Ambos recorren la tabla RESERVACIONES completa, la agrupan y la unen con tablas de catálogo, y se consultan con mucha más frecuencia de la que cambian los datos que resumen.

## Diseño de las vistas

El script 051, ejecutado como CITARI, crea MV_RESERVAS_DOMINIO_ESTADO_MES (150 filas) y MV_SERVICIOS_MAS_RESERVADOS (50 filas, con un índice por dominio y total para el ranking). Ambas usan BUILD IMMEDIATE, de modo que nacen con datos, y REFRESH COMPLETE ON DEMAND. Se descartó el refresco rápido (FAST) porque requiere una MV LOG sobre RESERVACIONES y SERVICIOS, es decir, un trabajo adicional en cada INSERT y UPDATE de la aplicación, justo en las tablas que la API escribe con más frecuencia; para reportes que toleran minutos de desfase, ese costo permanente en la ruta de escritura no se justifica. Tampoco se programó un refresco automático periódico: con 150 reservaciones el refresco completo tarda una fracción de segundo, y la cadencia concreta (por ejemplo, cada 15 minutos con un trabajo de DBMS_SCHEDULER o antes de cada cierre diario) es una decisión de negocio que queda como recomendación. El refresco manual se hace con DBMS_MVIEW.REFRESH. Ninguna tabla real se modificó.

## Resultados

La MV de resumen devuelve exactamente lo mismo que la consulta directa (0 filas de diferencia con MINUS en ambos sentidos). El plan del ranking cambia de un recorrido con unión y agrupación (costo 4, índices de SERVICIOS y RESERVACIONES) a un acceso por índice sobre la MV (costo 2). Con el mismo método de medición, 20.000 ejecuciones en PL/SQL y reloj de 10 ms, el resumen directo tomó 880 ms contra 360 ms de la MV, y el ranking 200 ms contra 90 ms (Tabla 1).

| Consulta | Directa (20.000 ejecuciones) | Con MV (20.000 ejecuciones) | Costo del plan |
|---|---|---|---|
| Resumen por estado y mes de un dominio | 880 ms | 360 ms | no medido |
| Top 5 servicios de un dominio | 200 ms | 90 ms | 4 contra 2 |

*Tabla 1. Consulta directa contra vista materializada (2026-12-08, evidencia en p4-mv.md).*

El resultado debe leerse con honestidad: con 150 reservaciones la mejora absoluta es de microsegundos por consulta y la base ya responde la consulta directa muy rápido. La ganancia relativa (de dos a dos veces y media) es la que escalaría con el volumen, porque el costo de la consulta directa crece con la tabla y el de la MV crece con el número de grupos. La demostración de refresco, hecha sobre una tabla de prueba propia para no tocar las reales, mostró el costo de este diseño: tras insertar 10 filas la MV siguió en 150 mientras la tabla tenía 160, y solo igualó después de DBMS_MVIEW.REFRESH. [Figura: plan de la consulta directa contra el plan de la MV]

## Desnormalización

El modelo está en tercera forma normal y ninguna de las 24 tablas se desnormalizó. La desnormalización controlada se aplica únicamente en las vistas materializadas, que son datos duplicados y derivados, reconstruibles en cualquier momento desde las tablas base, y cuyo desfase está acotado por la cadencia de refresco. Se consideró y descartó guardar columnas de total precalculado (por ejemplo, un contador de reservaciones en DOMINIOS o SERVICIOS) porque exigiría mantenerlo con triggers sobre las inserciones y cambios de estado de RESERVACIONES, introduciría contención de bloqueos sobre una fila popular, cambiaría tablas que la API lee y escribe y arriesgaría inconsistencias permanentes si un trigger falla; la MV ofrece el mismo beneficio sin esos riesgos. La regla de decisión del equipo es que una consulta de reporte se desnormaliza solo cuando se mide, con el volumen real, que la consulta directa deja de cumplir su objetivo de tiempo; con 1.500 filas esa condición no se da, y las MV quedan como diseño preparado para el crecimiento.

## Referencias

Oracle. (s. f.). *Basic materialized views* [Documentación]. Oracle Database Data Warehousing Guide. https://docs.oracle.com/en/database/oracle/oracle-database/

*Nota para el equipo: completar con la URL exacta del capítulo "Basic Materialized Views" y la del paquete DBMS_MVIEW de la versión usada.*
