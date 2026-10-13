# P4: Contexto, ERD y documento final

Responsable: _(nombre)_

Branch `feature/a1-contexto-erd-informe` · requisitos 1.2, 1.3, 2.1 y 7

**Depende de / desbloquea a:** el contexto (fila 1) y el borrador del ERD arrancan el día 1 en paralelo con P1, P2 y P3. El ERD final depende del merge de P2. La prueba final depende de P1 (`00-admin`), P2 (`01-ddl`) y P3 (`02-datos`). Al final P4 integra todo y genera el PDF.

Reglas generales en [README.md](README.md).

| # | Archivo | Qué hacer |
|---|---|---|
| 1 | `docs/oracle/informe/01-contexto.md` | **Problema:** negocios que agendan por WhatsApp o en papel, con dobles reservas, datos de clientes sin control, sin respaldos y sin saber quién cambió qué. **Justificación:** integridad con PK, FK y CHECK, aislamiento por negocio (multi-tenant), acceso por roles y perfiles, y disponibilidad en OCI. Base: `docs/overview.md`, quitando lo de SC-404. |
| 2 | `database/oracle/diagrams/` | ERD **con relaciones**. En SQL Developer: *File → Data Modeler → Import → Data Dictionary*, conectar como CITARI, seleccionar las 24 tablas y generar el modelo. Guardar `citari.dmd` y exportar `erd-relacional.png`. Mientras P2 termina, preparar el borrador con `database/diagrams/MODELO-RELACIONAL.md`. |
| 3 | `docs/oracle/informe/02-modelo-datos.md` | Incluir el ERD y explicar las entidades y sus cardinalidades. |
| 4 | `scripts/gen-full-script.py` | Cambiarlo para que una `01-ddl/*` y `02-datos/*` en `database/oracle/99-full-script.sql`. |
| 5 | (prueba final) | Ejecutar `099-teardown` → `00-admin/*` → `99-full-script.sql` en ADB, sin errores. Guardar la captura en evidencias. |
| 6 | Documento APA (Word o Google Docs) | Portada, índice, introducción, secciones 01 a 05 de todos, conclusiones, referencias APA 7 (documentación de Oracle) y anexos con el código. Exportar `SC_503_Avance1_<NumeroGrupo>.pdf`. |

## Listo cuando

- [ ] `docs/oracle/informe/01-contexto.md` con problema y justificación
- [ ] ERD con relaciones en `database/oracle/diagrams/` (`citari.dmd` y `erd-relacional.png`)
- [ ] `docs/oracle/informe/02-modelo-datos.md` con el ERD, las entidades y sus cardinalidades
- [ ] `scripts/gen-full-script.py` genera `database/oracle/99-full-script.sql` con `01-ddl/*` y `02-datos/*`
- [ ] Prueba final (`099-teardown` → `00-admin/*` → `99-full-script.sql`) sin errores, con captura en evidencias
- [ ] Documento APA completo y exportado como `SC_503_Avance1_<NumeroGrupo>.pdf`
- [ ] PR abierto a main y revisado por Handel
