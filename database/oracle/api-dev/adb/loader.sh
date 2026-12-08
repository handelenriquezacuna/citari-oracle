#!/bin/bash
# loader.sh: corre dentro del contenedor SQLcl (servicio adb-init de docker-compose.adb.yml).
#   loader.sh ping   -> prueba conexión (CITARI; si no existe, ADMIN)
#   loader.sh init   -> crea CITARI como ADMIN y carga api-dev 01..06 como CITARI
#   loader.sh check  -> conteos por tabla y objetos inválidos
#   loader.sh run <USUARIO> <ruta bajo database/oracle>  -> ejecuta un script como ese usuario
#       ADMIN usa ORACLE_ADMIN_PASSWORD, CITARI usa ORACLE_PASSWORD y cualquier otro
#       usuario <U> usa la variable <U>_PASSWORD. Como ADMIN, cada <U>_PASSWORD de usuarios
#       USR_* se publica al script como variable de sustitución &pw_<u> (en minúsculas).
#       El script decide su manejo de errores (WHENEVER SQLERROR CONTINUE si espera fallos).
# Credenciales: variables de entorno de .secrets/adb.env (nunca en argumentos ni en el repo).
# El wallet se monta en /wallet y TNS_ADMIN apunta ahí (ojdbc.properties lo usa).
set -uo pipefail

MODE="${1:-ping}"
DSN="${ORACLE_DSN:?falta ORACLE_DSN en .secrets/adb.env}"
CITARI_USER="${ORACLE_USER:-CITARI}"
ORACLE_DIR=/oracle           # database/oracle (solo lectura)
SQL_DIR=$ORACLE_DIR/api-dev
SQL=/opt/oracle/sqlcl/bin/sql

# run_as <usuario> <password> <comandos...>: ejecuta un bloque en SQLcl sin exponer la
# contraseña en la línea de comandos (va por stdin). Sale con error ante el primer ORA-.
run_as() {
  local user="$1" pw="$2"; shift 2
  "$SQL" -S -L /nolog <<SQL
WHENEVER SQLERROR EXIT FAILURE
WHENEVER OSERROR EXIT FAILURE
SET ECHO OFF
SET VERIFY OFF
connect ${user}/"${pw}"@${DSN}
$*
EXIT
SQL
}

need() { [ -n "${!1:-}" ] || { echo "[adb] falta $1 en .secrets/adb.env" >&2; exit 2; }; }

case "$MODE" in
  ping)
    if [ -n "${ORACLE_PASSWORD:-}" ] && run_as "$CITARI_USER" "$ORACLE_PASSWORD" \
        "SELECT 'OK '||USER||' @ '||SYS_CONTEXT('USERENV','DB_NAME') AS conexion FROM dual;"; then
      exit 0
    fi
    echo "[adb] CITARI no conecta (¿aún no existe?); probando ADMIN..." >&2
    need ORACLE_ADMIN_PASSWORD
    run_as ADMIN "$ORACLE_ADMIN_PASSWORD" \
      "SELECT 'OK '||USER||' @ '||SYS_CONTEXT('USERENV','DB_NAME') AS conexion FROM dual;"
    ;;

  init)
    need ORACLE_ADMIN_PASSWORD; need ORACLE_PASSWORD
    echo "[adb] 1/2 ADMIN: usuario CITARI y privilegios"
    run_as ADMIN "$ORACLE_ADMIN_PASSWORD" "DEFINE citari_pw = \"${ORACLE_PASSWORD}\"
@${SQL_DIR}/adb/00-crear-usuario-citari.sql" || { echo "[adb] ERROR creando CITARI" >&2; exit 1; }

    echo "[adb] 2/2 CITARI: esquema api-dev"
    for f in "$SQL_DIR"/0[1-6]-*.sql; do
      echo "[adb]   $(basename "$f")"
      start=$(date +%s)
      run_as "$CITARI_USER" "$ORACLE_PASSWORD" "SET DEFINE OFF
SET FEEDBACK OFF
@${f}" > /tmp/out.log 2>&1
      rc=$?
      if [ $rc -ne 0 ] || grep -qE '^(ORA|PLS|SP2)-' /tmp/out.log; then
        grep -E 'ORA-|PLS-|SP2-|Error' /tmp/out.log | head -20 >&2
        echo "[adb] ERROR en $(basename "$f") (rc=$rc)" >&2
        exit 1
      fi
      echo "[adb]     ok ($(( $(date +%s) - start ))s)"
    done
    echo "[adb] esquema cargado. Siguiente: make adb-check"
    ;;

  check)
    need ORACLE_PASSWORD
    run_as "$CITARI_USER" "$ORACLE_PASSWORD" "@${SQL_DIR}/adb/99-verificar.sql"
    ;;

  run)
    U="$(echo "${2:?uso: loader.sh run <USUARIO> <archivo>}" | tr '[:lower:]' '[:upper:]')"
    F="${3:?uso: loader.sh run <USUARIO> <archivo>}"
    [ -f "$ORACLE_DIR/$F" ] || { echo "[adb] no existe database/oracle/$F" >&2; exit 2; }
    case "$U" in
      ADMIN) VAR=ORACLE_ADMIN_PASSWORD ;;
      "$CITARI_USER") VAR=ORACLE_PASSWORD ;;
      *) VAR="${U}_PASSWORD" ;;
    esac
    need "$VAR"
    DEFS=""
    if [ "$U" = ADMIN ]; then
      for v in $(compgen -e | grep -E '^USR_[A-Z0-9_]+_PASSWORD$'); do
        n="pw_$(echo "${v%_PASSWORD}" | tr '[:upper:]' '[:lower:]')"
        DEFS+="DEFINE ${n} = \"${!v}\""$'\n'
      done
    fi
    echo "[adb] $F como $U"
    # Sin WHENEVER global: run_as lo fija en EXIT FAILURE; el script puede cambiarlo.
    run_as "$U" "${!VAR}" "${DEFS}@${ORACLE_DIR}/${F}"
    ;;

  *)
    echo "uso: loader.sh ping|init|check|run <USUARIO> <archivo>" >&2; exit 2 ;;
esac
