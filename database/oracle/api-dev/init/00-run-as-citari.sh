#!/bin/bash
# Init del contenedor gvenzl/oracle-free (montar en /container-entrypoint-initdb.d/).
# Ejecuta, como CITARI, los /opt/citari-dev/0*.sql que existan, en orden.
set -u
DIR=/opt/citari-dev
shopt -s nullglob
for f in "$DIR"/0*.sql; do
  echo "[citari-dev] ejecutando $(basename "$f")"
  sqlplus -s -L CITARI/"$APP_USER_PASSWORD"@//localhost/FREEPDB1 <<SQL
WHENEVER SQLERROR EXIT FAILURE
SET DEFINE OFF
@$f
EXIT
SQL
  rc=$?
  if [ $rc -ne 0 ]; then
    echo "[citari-dev] ERROR en $(basename "$f") (rc=$rc)" >&2
    exit 1
  fi
done
echo "[citari-dev] esquema de desarrollo cargado"
