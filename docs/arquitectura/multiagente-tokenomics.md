# Desarrollo multi-agente y tokenomics

Documento de defensa del proyecto Citari (SC-503 Administración de Bases de Datos). Describe cómo se organizó el trabajo con agentes de IA, qué se midió y qué criterios se usan para elegir modelo y tamaño de cada tarea.

## 1. Qué es el desarrollo multi-agente en este proyecto

El desarrollo se organiza con un **orquestador** y varios **agentes**:

- **Orquestador** (sesión principal, el modelo más capaz y más caro). Piensa, divide el trabajo, revisa resultados e integra. No ejecuta tareas mecánicas.
- **Agentes** (sesiones acotadas, con modelo más barato cuando la tarea lo permite). Ejecutan una tarea concreta con una lista cerrada de archivos.

Reglas de operación:

1. **Archivos disjuntos.** Dos agentes nunca editan el mismo archivo en la misma ola. Si hay que tocar un archivo compartido, lo integra el orquestador después.
2. **Contrato primero.** Antes de lanzar agentes en paralelo, el orquestador fija los nombres compartidos (tablas, variables de entorno, alias de conexión, comandos `make`, URLs) en un **brief común**. Cada agente lo lee; el brief se escribe una vez y no se repite en cada prompt.
3. **Entradas y salidas explícitas.** Cada agente recibe las rutas que debe leer y la lista exacta de archivos que puede crear o editar.
4. **DoD verificable.** Cada tarea termina con un comando que da OK o FAIL (por ejemplo, `make adb-check` o `npx playwright test`).
5. **Reporte corto.** Cada agente responde en máximo 5 líneas: qué hizo, resultado del DoD y dudas. El orquestador no lee transcripciones completas.
6. **Prohibiciones.** Los agentes no hacen commit ni push. Los commits y los push los hace el desarrollador humano, que revisa cada cambio antes de integrarlo.
7. **Seguridad en el brief.** Ningún agente escribe hostnames de OCI, prefijos de tenant, contraseñas, OCIDs ni nombres de personas del equipo, y no lee `.secrets/` ni `.env`.

## 2. Tokenomics: matriz tarea → modelo

El costo de un agente es lineal por token: no hay umbral gratuito. Cada agente arranca en frío, así que paga por volver a leer el contexto que necesita. Por eso el criterio principal es **cuánto contexto necesita la tarea** y **cuánto hay que decidir**.

| Tipo de tarea | Ejemplos en el proyecto | Agente | Modelo | Razón |
|---|---|---|---|---|
| Mecánica con pasos exactos | mover o renombrar archivos, crear carpetas, correr tests, aplicar un cambio ya decidido | general-purpose | **Haiku** | Es el modelo más barato por token. Alcanza cuando no hay que decidir y el contexto es chico (menos de unos 100k tokens). |
| Inventario o búsqueda (solo lectura) | dónde se usa una función, qué archivos referencian una variable | Explore | **Haiku** (Sonnet si cruza más de 3 carpetas) | Lectura acotada; se pide una conclusión, no una lista. |
| Redacción con fuente clara | guías, README, runbooks, documentación de defensa | general-purpose | **Sonnet** | Hace falta criterio para redactar y citar la fuente correctamente. |
| Código con contrato definido | conversor de seed, capa de base de datos dual, componentes de UI, tests E2E | general-purpose | **Sonnet** | Adaptar código a un contrato exige leer la fuente y validar; Haiku se queda corto cuando hay que decidir. |
| Diseño, concurrencia, seguridad | control de doble reserva, modelo de transacciones, revisión de permisos | Plan o general-purpose | **Opus** | Se usa poco y con alcance acotado, porque el error en diseño es el más caro. |
| Integración y decisiones | unir olas, resolver conflictos, fijar el contrato | orquestador | (sesión principal) | Requiere el contexto completo del proyecto. |

Criterio de costo: un agente Haiku con contexto chico cuesta menos que un Sonnet con el mismo trabajo, y un Opus solo se justifica donde un error de diseño sea caro. Si un agente gasta más de lo esperado, la causa casi siempre es **lo que lee**, no lo que escribe.

## 3. Datos medidos

Tabla de agentes del proyecto, con tokens, tool uses y resultado. Los datos son los reportados por el entorno al terminar cada agente.

| Agente | Modelo | Tarea | Tokens | Tool uses | Resultado |
|---|---|---|---|---|---|
| E1 | haiku | crear repo (se detuvo en autenticación de GitHub) | 24k | 2 | correcto, se detuvo bien |
| E2 | haiku | `git mv`, carpetas, `.gitignore`, inventario de rutas | 25k | 8 | correcto al primer intento |
| E3 | sonnet | README de conexión + README raíz | 40k | 5 | correcto |
| E4 | sonnet | 5 archivos de tareas copiados del plan | 41k | 7 | correcto |
| G1 | sonnet | guía P1 con SQL de ejemplo | 43k | 5 | correcto, 3 dudas útiles |
| G2 | sonnet | guía P2 con DDL real | 50k | 4 | correcto |
| G3 | sonnet | guía P3 + prototipo del generador probado | 87k | 12 | correcto, se pasó de alcance (prototipo) |
| G4 | sonnet | guía P4 + plantillas APA | 48k | 5 | correcto |
| I1 | sonnet | inventario SQL de 13 repos (solo lectura) | 109k | 14 | correcto; leyó todo: usar Explore o partir por carpeta |
| I2 | sonnet | stack + E2E + recorrido de flujos de la UI | 134k | 56 | correcto, 23 fallas con archivo:línea; tarea larga por naturaleza |
| B1 | sonnet | esquema Oracle + conversor de seed + init, validado en contenedor | 64k | 13 | correcto |
| B2 | sonnet | 33 objetos PL/SQL + prueba de humo en contenedor | 106k | 18 | correcto; tarea de diseño, justifica el costo |
| B3 | sonnet | capa de base de datos dual, errores, config, compose, tests | 76k | 14 | correcto |
| B4a | sonnet | SQL neutral en 6 repositorios + mappers | 74k | 13 | correcto; generó 1 test roto ajeno (resuelto por continuación del mismo agente) |
| B4b | sonnet | SQL neutral en 7 repositorios + mappers | 67k | 13 | correcto; reportó un falso positivo (leyó un archivo a medio editar) |
| W1 | sonnet | suite Playwright de 9 specs contra ADB | 171k | 69 | correcto, encontró un bug real (calendario) |
| W2 | sonnet | documento de workflow y locks con citas verificadas | 183k | 33 | correcto; leer 15 archivos fuente es caro |
| D1 | sonnet | demo completa por API + 55 consultas verificadas + guion | 266k | 75 | correcto pero 4 veces el umbral; debió partirse en tres tareas |

Conclusiones que se usan como reglas:

- **Piso por agente: unos 25k tokens.** Una tarea que cabe en menos de 3 comandos y cuyo contexto ya tiene el orquestador se hace en línea, sin agente.
- **Inventarios grandes cuestan más de 100k.** Se parten por carpeta o se pide solo la tabla, sin leer cada archivo completo.
- **El costo sube con lo que el agente lee**, no con lo que escribe.
- **Dos agentes que leen el mismo archivo mientras otro lo edita** pueden reportar falsos positivos. El orquestador verifica con `grep` antes de actuar.
- **Haiku alcanza** para lo mecánico con pasos exactos. **Sonnet** hace falta cuando hay que redactar o adaptar código leyendo una fuente.

## 4. Olas de trabajo y reglas de recalibración

### Olas

| Ola | Quién | Qué | Costo típico |
|---|---|---|---|
| 0. Inventario | 1 agente Explore (Haiku) | mapa de lo que hay y de lo que se rompe | ~25k |
| 1. Contrato | orquestador | brief común con nombres, firmas y criterios | bajo (ya tiene el contexto) |
| 2. Ejecución | N agentes en paralelo (Sonnet o Haiku), lanzados en un solo mensaje | cada uno con su conjunto de archivos | 25k a 50k por agente |
| 3. Verificación | 1 agente Haiku o el orquestador | correr tests, build y lint; reportar solo fallas | ~25k |
| 4. Corrección | continuar el **mismo** agente | arreglar lo que falló | mucho menos que lanzar uno nuevo |
| 5. Entrega | orquestador al desarrollador | resumen y comandos git listos para revisar | bajo |

Para corregir algo de un agente se continúa ese mismo agente. Uno nuevo tendría que volver a leer todo el contexto.

### Recalibración

Después de cada ola se agregan a la tabla de la sección 3 los tokens, los tool uses y el resultado (correcto, necesitó corrección o falló).

- Si un agente **Haiku** necesita corrección dos veces en el mismo tipo de tarea, ese tipo de tarea pasa a **Sonnet**.
- Si un agente **Sonnet** termina con menos de 4 tool uses en una tarea mecánica, la siguiente vez de ese tipo va con **Haiku**.
- Si un agente supera **60k** tokens, la tarea era demasiado grande o le faltó contrato: se parte o se precisa el brief.

## 5. Aplicación en esta etapa (ola 2 del brief)

La ola 2 del brief de infraestructura ADB (`citarioracle`) y del sitio de defensa se ejecuta con cuatro frentes en paralelo:

| Frente | Responsable | Modelo | Alcance | Por qué ese modelo |
|---|---|---|---|---|
| Loader ADB, compose y Makefile | orquestador | (sesión principal) | `make adb-*`, `docker-compose.adb.yml`, carga del esquema `CITARI` | Integra el contrato del brief y depende de decisiones de conexión y de seguridad. |
| Sitio de defensa en GitHub Pages | agente | Sonnet | páginas del sitio a partir de la guía y del brief | Redacción y maquetado con fuente clara; requiere criterio. |
| Runbook de infraestructura | agente | Haiku | pasos del flujo de wallet, `adb-ping`, `adb-init`, `adb-check`, `adb-up` y problemas típicos (ORA-01017, ORA-28000, ORA-12506, DPY-4011, ORA-01950) | Pasos exactos tomados del brief; no hay que decidir. |
| Documento de multi-agente y tokenomics | agente | Haiku | este documento | Redacción a partir de una fuente ya escrita y sin decisiones pendientes. |

Cada frente tiene archivos disjuntos. Ningún agente hace commit ni push. El DoD del frente de documentación es verificar que no aparezcan nombres de personas del equipo y que el documento tenga al menos seis secciones de nivel 2.

## 6. Antipatrones

Errores que ya ocurrieron en el proyecto o estuvieron a punto de ocurrir, y la regla que los evita:

- **Un agente hace commit.** Viola la regla de que el desarrollador revisa cada cambio. Ocurrió una vez y se corrigió con un `reset --soft`. Regla: el prompt prohíbe commit y push de forma explícita.
- **Commitear documentación interna de orquestación.** Esa documentación queda excluida en `.git/info/exclude`.
- **Prompt vago** tipo "mejora la UI". El agente lee todo y gasta más de 80k tokens sin foco. Regla: siempre una lista concreta de fallas o de pasos primero.
- **Lanzar un agente para algo que se resuelve en un comando.** Paga el piso de unos 25k tokens sin necesidad.
- **Dos agentes sobre el mismo archivo.** Produce conflictos y falsos positivos. Regla: archivos disjuntos por ola.
- **Tareas de más de 150k tokens sin partir** (suites E2E completas, demo completa). Regla: partir en tareas de menos de 60k.
- **Relanzar un agente nuevo para corregir** en lugar de continuar el existente. Regla: corrección siempre con el mismo agente.
