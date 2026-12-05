# Entrega final de SC-503 (30%, con defensa)

El Avance 1 ya se entregó. Esta carpeta tiene una guía por persona para lo que falta. Lee esta página (5 minutos) y después tu guía.

| Persona | Tema | Guía | Punto del enunciado |
|---|---|---|---|
| P1 | Permisos por tabla y auditoría | [P1-usuarios-auditoria.md](P1-usuarios-auditoria.md) | 1 y 2 (auditoría) |
| P2 | Seguridad y cifrado | [P2-seguridad-cifrado.md](P2-seguridad-cifrado.md) | 2 |
| P3 | Monitoreo y optimización | [P3-monitoreo-optimizacion.md](P3-monitoreo-optimizacion.md) | 4 |
| P4 | Respaldos, vistas materializadas e informe | [P4-respaldos-mv-informe.md](P4-respaldos-mv-informe.md) | 3 y 5 |

## Qué ya existe (entregado en el Avance 1)

- Base de Citari en Oracle Autonomous Database con **24 tablas** y **1.500 filas** (50 por tabla, 150 en bloques, reservaciones y códigos de rastreo).
- **30 índices**: 27 de llaves foráneas y 3 de consulta.
- **2 perfiles**: `PERFIL_ADMINISTRATIVO` (3 intentos, 1 sesión, 15 min de inactividad, contraseña 60 días) y `PERFIL_OPERATIVO` (3 intentos, 2 sesiones, 30 min, 90 días).
- **3 roles**: `ROL_SUPERADMIN`, `ROL_DUENO_DOMINIO`, `ROL_AUDITOR`.
- **3 usuarios**: `USR_SUPERADMIN`, `USR_DUENO`, `USR_AUDITOR`. Hoy solo tienen `CREATE SESSION`: **no tienen ningún permiso sobre las tablas**. Eso lo cierra P1.
- Objetos PL/SQL (funciones, vistas, procedimientos y triggers) en `database/oracle/api-dev/`. Sirven de base para las consultas de P3 y las vistas materializadas de P4.

## Qué hay que entregar

Cada persona entrega **únicamente de forma digital** por el Campus Virtual: **un comprimido con el PDF y los scripts**, con nombre `SC_503_Avance2_<NumeroGrupo>` (así lo llama el enunciado, aunque el título diga "Entrega final"). Además hay defensa: cada quien explica su parte.

El informe técnico debe incluir: descripción completa del sistema, configuraciones y estrategias, resultados de pruebas de seguridad y rendimiento, justificación de decisiones y **todo el código y los scripts**.

## Orden de trabajo y dependencias

```
Ya mismo    P1 grants de tablas ──► desbloquea las pruebas de P2 y la auditoría
            P2 diseña el cifrado   (no depende de nadie para elegir columnas y escribir funciones)
            P3 plan de monitoreo y búsqueda de consultas lentas (la base ya tiene datos)
            P4 plan de respaldos y diseño de vistas materializadas
Después     P1 auditoría ──► P2 y P3 usan los usuarios con permisos reales para sus pruebas
            P4 ejecuta respaldo y restauración
Al final    P4 integra el informe, todos revisan, se arma el comprimido y se ensaya la defensa
```

## Cómo trabajamos

- Branch por persona, PR a `main`, nadie hace push directo a `main`.
- Scripts con **Run Script (F5)**, sin ningún `ORA-` en Script Output y re-ejecutables.
- Cada script empieza con 3 líneas de comentario: qué hace, quién lo ejecuta (ADMIN o CITARI) y en qué orden.
- Ninguna contraseña ni el wallet en el repo.
- Dónde va cada cosa:

| Qué | Dónde |
|---|---|
| Permisos y auditoría (P1) | `database/oracle/00-admin/` |
| Seguridad y cifrado (P2) | `database/oracle/03-seguridad/` |
| Monitoreo y optimización (P3) | `database/oracle/04-monitoreo/` |
| Respaldos y vistas materializadas (P4) | `database/oracle/05-respaldos-mv/` |
| Evidencias (capturas y salidas) | `docs/oracle/evidencias/final/` |
| Texto de tu sección del informe | `docs/oracle/informe-final/` |

## Para confirmar con el profesor (Néstor Alejandro Morales Rodríguez)

1. El enunciado pide **Enterprise Manager**. Autonomous Database no usa el clásico. ¿Se acepta SQL Developer, Database Actions y Performance Hub de la consola de OCI?
2. Los **respaldos** de Autonomous Database son automáticos y los gestiona Oracle. ¿Basta con describirlos y probar una restauración, o quiere también un respaldo propio (por ejemplo, exportación con Data Pump)?
