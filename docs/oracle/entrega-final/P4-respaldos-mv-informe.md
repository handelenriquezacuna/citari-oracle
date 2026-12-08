# P4: Respaldos, vistas materializadas e informe

Responsable: _(nombre)_ · Se conecta como **CITARI** y usa la consola de OCI · Branch: `feature/final-respaldos-mv-informe`

Enunciado: *3. Gestión administrativa* (plan de respaldos y recuperación diseñado y ejecutado; vistas materializadas y desnormalización) y *5. Entrega final* (informe técnico).

## Qué entregas

- `docs/oracle/informe-final/p4-plan-respaldos.md`: el plan.
- `database/oracle/05-respaldos-mv/051-vistas-materializadas.sql`: vistas materializadas y su refresco.
- `docs/oracle/evidencias/final/p4-respaldos.md` y `p4-mv.md`: capturas de cada paso.
- El **informe técnico final** integrado y el comprimido de entrega.

## Parte A: respaldos y recuperación

### Diseño

Una tabla con qué se respalda, cada cuánto, cuánto se conserva y dónde. Define dos números y explícalos:

- **RPO**: cuántos datos se tolera perder (por ejemplo, "hasta 1 día").
- **RTO**: cuánto se tolera tardar en volver a operar.

Autonomous Database hace respaldos automáticos y los gestiona Oracle. Abre la consola de OCI, mira la configuración real de tu instancia (frecuencia y retención) y **cita esos valores en el informe**, no los de memoria. Tu plan debe decir qué agregas encima de eso.

### Ejecución

El enunciado pide ejecutarlo. Como mínimo:

1. Un **respaldo manual** desde la consola.
2. Una **restauración probada**: restaurar o clonar a un punto en el tiempo y comprobar que los datos están completos.
3. Opcional y valioso: una **exportación lógica** del esquema `CITARI` (Data Pump) como segundo nivel de protección. Si no la haces, explica por qué.

Prueba concreta: antes del respaldo cuenta las filas (deben ser 1.500 en total), borra o cambia un dato en la **copia**, restaura y vuelve a contar.

```sql
SELECT table_name, num_rows FROM user_tables ORDER BY table_name;
```

Haz la restauración sobre un clon y no sobre la base real, para no arriesgar lo ya entregado.

## Parte B: vistas materializadas y desnormalización

Una vista materializada guarda el resultado de una consulta y se refresca cuando tú decides. Sirve para reportes pesados que no necesitan estar al segundo.

Candidatos naturales en Citari (elige 1 o 2 y justifica):

- Reservaciones por dominio, estado y mes (resumen para un panel de negocio).
- Servicios más reservados por dominio.

```sql
CREATE MATERIALIZED VIEW mv_reservaciones_resumen
  BUILD IMMEDIATE
  REFRESH COMPLETE ON DEMAND
AS
SELECT ... ;
```

Necesitas `GRANT CREATE MATERIALIZED VIEW TO citari;` como ADMIN. Decide el tipo de refresco (completo o rápido), cada cuánto y por qué. Demuestra la ganancia: compara el plan o el tiempo de la consulta directa contra el de la vista materializada (puedes coordinar con P3).

**Desnormalización:** el modelo está en 3FN, así que cualquier desnormalización es una decisión consciente. Elige un caso donde ayude (por ejemplo, guardar un total precalculado) y explica el costo: el dato duplicado se puede desactualizar. Si decides que no aplica, justifícalo con evidencia: el enunciado dice "donde sea aplicable".

## Parte C: informe técnico final

Estructura sugerida, con quién escribe cada parte:

| Sección | Quién |
|---|---|
| Portada, introducción y descripción completa del sistema (resumen del Avance 1) | P4 |
| Permisos y auditoría | P1 |
| Seguridad y cifrado, con resultados de pruebas | P2 |
| Monitoreo y optimización, con resultados de rendimiento | P3 |
| Respaldos, vistas materializadas y desnormalización | P4 |
| Justificación de decisiones técnicas | cada quien en su sección |
| Anexo con **todo** el código y los scripts | todos, P4 ordena |
| Referencias | todos, P4 unifica |

Formato Fidélitas (APA 7): Times New Roman 12, interlineado 1.5, texto justificado, sangría de 1 cm, márgenes de 2,54 cm, número de página arriba a la derecha, tablas y figuras numeradas desde 1 y citadas antes de mostrarse. Hay una plantilla de Word del Avance 1 que se reutiliza.

Cuando todos pasen su texto: revisión cruzada (cada sección la lee alguien distinto), prueba de que los scripts corren de cero en orden, exportar el PDF y armar el comprimido `SC_503_Avance2_<NumeroGrupo>` con el PDF y los scripts.

## Verificación final

- [ ] El plan de respaldos tiene RPO, RTO, frecuencia y retención, con los valores reales de la consola.
- [ ] Hay un respaldo manual y una restauración probada con conteo de filas antes y después.
- [ ] Al menos una vista materializada creada, refrescada y comparada con la consulta directa.
- [ ] El informe incluye todas las secciones y todo el código.
- [ ] El comprimido tiene el nombre correcto y se abre.

## Errores comunes

- **ORA-01031** al crear la vista materializada: falta el `GRANT` de ADMIN.
- Restaurar sobre la base real. Usa un clon.
- Describir los respaldos de Oracle sin haber mirado la consola.
