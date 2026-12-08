# P3: Monitoreo y optimización

Responsable: _(nombre)_ · Se conecta como **CITARI** (y ADMIN para ver vistas del diccionario) · Branch: `feature/final-monitoreo-optimizacion`

Enunciado: *4. Monitoreo y optimización* (plan de monitoreo con disponibilidad, desempeño y capacidad; identificar consultas ineficientes y optimizarlas; usar herramientas administrativas).

## Qué entregas

- `docs/oracle/informe-final/p3-plan-monitoreo.md`: el plan de monitoreo.
- `database/oracle/04-monitoreo/041-consultas-monitoreo.sql`: las consultas que usas para medir.
- `database/oracle/04-monitoreo/042-optimizacion.sql`: las consultas lentas encontradas y su versión optimizada.
- `docs/oracle/evidencias/final/p3-monitoreo.md`: planes de ejecución antes y después y capturas de las herramientas.

## Paso 1: plan de monitoreo

Una tabla con **qué se mide, con qué herramienta, cada cuánto y desde qué valor se actúa**. Las tres categorías del enunciado:

| Categoría | Qué medir (ejemplos) | Dónde verlo |
|---|---|---|
| Disponibilidad | Estado de la instancia, conexiones fallidas, notificaciones de la consola | Consola de OCI, alarmas |
| Desempeño | CPU, tiempo de las consultas más lentas, esperas, sesiones activas | Performance Hub, Database Actions, `V$SQL`, `V$SESSION` |
| Capacidad | Almacenamiento usado, crecimiento por tabla, sesiones simultáneas contra el límite del perfil | Consola de OCI, `DBA_SEGMENTS`, `USER_SEGMENTS` |

Escribe umbrales reales y decididos por ti (por ejemplo, "si el almacenamiento pasa de X%, se revisa"), no números al azar. Para cada categoría di **quién actúa y qué hace**.

## Paso 2: encontrar consultas ineficientes

La base tiene 1.500 filas: casi todo será rápido. Eso no impide encontrar problemas reales. Opciones:

- Ordena las consultas que ya corrieron por costo:

```sql
SELECT sql_id, executions, ROUND(elapsed_time/1000) AS ms_total, buffer_gets, sql_text
FROM   v$sql
WHERE  parsing_schema_name = 'CITARI'
ORDER  BY buffer_gets DESC
FETCH FIRST 10 ROWS ONLY;
```

- Corre las vistas del sistema (`v_agenda_diaria`, `v_detalle_reservaciones`, `v_estado_disponibilidad` en `database/oracle/api-dev/04-vistas.sql`) y mira sus planes con `EXPLAIN PLAN` o `DBMS_XPLAN.DISPLAY_CURSOR`.
- Para que la diferencia se note, prueba con **más volumen** en una copia de las tablas grandes (bloques y reservaciones) y no en las reales.

Busca `TABLE ACCESS FULL` donde esperabas un índice, ordenamientos que se podrían evitar y joins que leen de más.

## Paso 3: optimizar y demostrar

Para cada consulta lenta, muestra **antes y después** con el mismo método: plan de ejecución y una medida (tiempo o lecturas lógicas). Acciones típicas: crear o ajustar un índice, reescribir la consulta, recolectar estadísticas (`DBMS_STATS.GATHER_TABLE_STATS`). Si un cambio no mejora nada, dilo: también es un resultado válido.

Cuidado con duplicar índices: el Avance 1 (sección 5.2) ya cubrió las 31 llaves foráneas y creó 30 índices en total (27 de llaves foráneas y 3 de consulta). Revisa `USER_IND_COLUMNS` antes de crear otro.

**No repitas la consulta de agenda diaria**: el Avance 1 (sección 5.3) ya mostró su plan antes y después de `ix_reserv_dominio_fecha`. Elige otras consultas (por ejemplo `v_detalle_reservaciones` o `v_estado_disponibilidad`) para la entrega final.

## Paso 4: herramientas

El enunciado pide SQL Developer y Enterprise Manager. Usa SQL Developer (plan de ejecución, Autotrace, monitor de sesiones) y las herramientas de la consola de OCI (Performance Hub, Database Actions). Guarda una captura de cada una usada. **Pregunta al profesor** si aceptan estas en lugar del Enterprise Manager clásico y escribe su respuesta en el informe.

## Verificación final

- [ ] El plan cubre disponibilidad, desempeño y capacidad, con umbrales.
- [ ] Hay al menos una consulta ineficiente identificada con evidencia, y su versión optimizada con la comparación.
- [ ] Hay capturas de SQL Developer y de la consola.
- [ ] Ningún índice nuevo duplica uno existente.

## Texto para el informe (2 páginas)

El plan de monitoreo, cómo detectaste las consultas, qué cambiaste y la mejora obtenida.

## Errores comunes

- **ORA-00942** al consultar `V$SQL` o `DBA_*`: falta permiso. Pídelo a P1 o ADMIN.
- Comparar tiempos de una consulta ya en caché contra una fría: usa lecturas lógicas o repite varias veces.
- Optimizar sin medir antes.
