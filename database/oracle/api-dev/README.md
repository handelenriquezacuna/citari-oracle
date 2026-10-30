# api-dev: esquema Oracle PROVISIONAL para desarrollar la API

Esquema de desarrollo, solo para construir y probar la API contra Oracle. El
esquema oficial del curso lo hace el equipo en `database/oracle/01-ddl` y
`02-datos`; cuando exista, la API apunta a ese.

Archivos (se ejecutan en orden, como el usuario `CITARI`):

- `01-tablas.sql`: 24 tablas (mismos nombres y columnas que `sqlserver-legacy`). Re-ejecutable.
- `02-seed.sql`: datos, GENERADO (no editar a mano).
- `03-funciones.sql`, `04-vistas.sql`, `05-procedimientos.sql`, `06-triggers.sql`: objetos PL/SQL.
- `init/00-run-as-citari.sh`: init del contenedor; ejecuta los `0*.sql` que existan y falla si alguno da error.
- `tools/tsql_seed_to_oracle.py`: convierte `database/sqlserver-legacy/03-seed-data.sql` a Oracle.

## Levantar el contenedor

```
docker run -d --name citari-ora -p 11521:1521 \
  -e ORACLE_PASSWORD=Dev_Pass_123 -e APP_USER=CITARI -e APP_USER_PASSWORD=Citari_Dev_123 \
  -v "$PWD/database/oracle/api-dev:/opt/citari-dev:ro" \
  -v "$PWD/database/oracle/api-dev/init:/container-entrypoint-initdb.d:ro" \
  gvenzl/oracle-free:23-slim-faststart
```

Esperar a `DATABASE IS READY TO USE` en `docker logs`. DSN desde el host:
`localhost:11521/FREEPDB1`, usuario `CITARI`.

## Regenerar el seed

```
python3 database/oracle/api-dev/tools/tsql_seed_to_oracle.py          # escribe 02-seed.sql
python3 database/oracle/api-dev/tools/tsql_seed_to_oracle.py --check  # verifica sin escribir
```

Los IDs son explícitos (1..N, igual que el legacy) y cada tabla termina con
`COMMIT` y `ALTER TABLE ... START WITH LIMIT VALUE` para que la identity siga
desde el máximo. El seed se carga antes de crear los triggers (`06-triggers.sql`).
