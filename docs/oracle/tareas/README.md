# Tareas del Avance 1

**Para todos**
- Repo: `github.com/handelenriquezacuna/citari-oracle` (lo crea P1 el día 1).
- Cada uno trabaja en su branch y abre un PR a `main`. Handel revisa. Nadie hace push directo a `main`.
- Conexión: SQL Developer con el wallet. Los pasos están en `database/oracle/README-conexion.md`. **No suban el wallet ni contraseñas.**
- El código original de SQL Server queda en `database/sqlserver-legacy/` como referencia para copiar.
- Cada persona escribe la sección de su parte del informe en `docs/oracle/informe/`.

**Orden:** día 1, P1 crea los usuarios (el repo ya existe). En paralelo, P2 escribe las tablas, P3 el generador y P4 el contexto. Cuando P2 hace merge, P3 corre el seed y los índices, P1 los grants y P4 el ERD. Al final, P4 integra y genera el PDF.

## Índice

| Persona | Tema | Archivo | Requisitos del enunciado |
|---|---|---|---|
| P1 | Entorno, esquemas y usuarios | [P1-entorno-usuarios.md](P1-entorno-usuarios.md) | 3, 4 y 5.1 |
| P2 | Tablas y restricciones (modelo físico) | [P2-tablas.md](P2-tablas.md) | 2.2 y 5.2 |
| P3 | Datos de prueba e índices | [P3-datos-indices.md](P3-datos-indices.md) | 5.3 y 6 |
| P4 | Contexto, ERD y documento final | [P4-contexto-erd-informe.md](P4-contexto-erd-informe.md) | 1.2, 1.3, 2.1 y 7 |
