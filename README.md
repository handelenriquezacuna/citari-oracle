# Citari Oracle

Citari es una plataforma multi tenant de reservas para negocios de servicios: cada negocio (dominio) administra sus servicios, localidades, horarios, clientes y reservaciones sobre un modelo de 24 tablas. Este repositorio adapta ese modelo a Oracle Autonomous Database en OCI.

## Propósito

Proyecto del curso SC-503 Administración de Bases de Datos (Universidad Fidélitas). El énfasis está en la administración de la base de datos: perfiles, roles, usuarios, quotas, auditoría y seguridad, dentro de las restricciones de Autonomous Database (solo existe el tablespace DATA, sin acceso a SYS ni a RMAN).

## Estado

Avance 1 en curso.

## Integrantes

- Handel Simón Enriquez Acuña

## Esquemas previstos

| Esquema | Función |
| --- | --- |
| `CITARI` | Dueño de los datos. |
| `CITARI_AUD` | Auditoría. |
| `CITARI_ADMIN` | Rol administrativo. |
| `CITARI_APP` | Acceso de aplicación. |
| `CITARI_REPORTES` | Consultas de reportes. |

## Estructura del repositorio

```text
database/
  oracle/
    00-admin/        Scripts como ADMIN: perfiles, roles, usuarios, quotas, teardown
    01-ddl/          Scripts como CITARI: tablas, constraints, índices, comentarios
    02-datos/        Datos semilla (seed)
    diagrams/        ERD de Data Modeler
    README-conexion.md
  sqlserver-legacy/  Scripts T-SQL originales (referencia)
docs/
  oracle/tareas/     Tareas del grupo por avance
apps/                En parking (api, frontend)
```

## Levantar todo contra Oracle Autonomous Database (Docker)

Requisitos: Docker Desktop y `make`. Instancia OCI: `citarioracle` (ATP), conexión por wallet mTLS.

```bash
# 1. Wallet descomprimido en .secrets/oracle-wallet/ y credenciales en .secrets/adb.env
cp .secrets.example/adb.env.example .secrets/adb.env   # llenar contraseñas (canal privado)
make adb-ping     # prueba conexión con SQLcl en Docker
make adb-init     # crea CITARI (ADMIN) y carga database/oracle/api-dev
make adb-check    # conteos por tabla y objetos inválidos
make adb-up       # web :3000 + API :8000 contra la ADB
```

Guía completa: [docs/infra-adb-citarioracle.md](docs/infra-adb-citarioracle.md). Sitio de arquitectura para la defensa: [site/index.html](site/index.html). Método de trabajo con agentes: [docs/arquitectura/multiagente-tokenomics.md](docs/arquitectura/multiagente-tokenomics.md).

## Documentación

- [database/oracle/README-conexion.md](database/oracle/README-conexion.md): conexión con wallet desde SQL Developer, orden de ejecución y solución de errores comunes.
- [docs/oracle/tareas/README.md](docs/oracle/tareas/README.md): índice de tareas del grupo.

## Flujo de trabajo

1. Cada tarea se desarrolla en una rama propia con el nombre `feature/a1-<tema>`.
2. Los cambios se integran a `main` únicamente mediante Pull Request.
3. Handel realiza la revisión (review) y la aprobación del PR.
4. Nunca se hace push directo a `main`.
5. El wallet y las contraseñas jamás se suben al repositorio.

## En parking

Estos componentes se conservan en el repositorio, pero no se usan en esta fase:

- `apps/api` (backend FastAPI).
- `apps/frontend` (aplicación Next.js).
- `docker-compose.yml` de SQL Server.

## Versión SQL Server

La versión original para SQL Server (curso SC-404) se conserva en el tag `sqlserver-final` y, como referencia, en `database/sqlserver-legacy/`.
