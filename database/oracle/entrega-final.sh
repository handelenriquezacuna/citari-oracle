#!/bin/bash
# entrega-final.sh: ejecuta, en orden, todos los scripts de la entrega final de SC-503 contra la ADB.
#   database/oracle/entrega-final.sh construir   -> P0 (datos) + P1 + P2 + P4 (MV) + P3 + verificación + P4 (respaldo)
#   database/oracle/entrega-final.sh pruebas     -> pruebas de permisos (P1) y de seguridad (P2)
# Lo llaman `make adb-entrega-final CONFIRMAR=si` (antes recarga las tablas con `make adb-init`)
# y `make adb-pruebas-final`. Cada paso es USUARIO:ruta-bajo-database/oracle y usa `make adb-sql`.
set -euo pipefail
cd "$(dirname "$0")/../.."

CONSTRUIR=(
  # P0: datos del Avance 1 (1.500 filas)
  CITARI:02-datos/021-ampliar-a-1500.sql
  # P1: perfiles, roles, usuarios, permisos y auditoría
  ADMIN:00-admin/001-perfiles.sql
  ADMIN:00-admin/002-roles.sql
  ADMIN:00-admin/003-usuarios.sql
  ADMIN:00-admin/004-grants-tablas.sql
  ADMIN:00-admin/005-auditoria.sql
  # P2: cifrado de columna (llave en CITARI_SEC) y Data Redaction
  ADMIN:03-seguridad/031-cifrado.sql
  CITARI:03-seguridad/031b-cifrado-citari.sql
  ADMIN:03-seguridad/031c-grants-roles.sql
  ADMIN:03-seguridad/033-redaccion.sql
  # P4: vistas materializadas
  CITARI:05-respaldos-mv/051-vistas-materializadas.sql
  # P3: optimización (copias PERF_) y monitoreo
  CITARI:04-monitoreo/042-optimizacion.sql
  ADMIN:04-monitoreo/043-medicion-admin.sql
  ADMIN:04-monitoreo/041-consultas-monitoreo.sql
  # Recompilación y verificación (0 inválidos, 1.500 filas)
  CITARI:99-recompilar-y-verificar.sql
  # P4: respaldo lógico y restauración probada en CITARI_RESTORE
  ADMIN:05-respaldos-mv/052-exportar-datapump.sql
  ADMIN:05-respaldos-mv/053-restaurar-datapump.sql
)

PRUEBAS=(
  USR_AUDITOR:00-admin/006a-pruebas-auditor.sql
  USR_DUENO:00-admin/006b-pruebas-dueno.sql
  USR_SUPERADMIN:00-admin/006c-pruebas-superadmin.sql
  ADMIN:00-admin/007-eventos-auditoria.sql
  ADMIN:03-seguridad/032a-pruebas-seguridad-admin.sql
  CITARI:03-seguridad/032b-pruebas-seguridad-citari.sql
  USR_AUDITOR:03-seguridad/032c-pruebas-seguridad-auditor.sql
  USR_SUPERADMIN:03-seguridad/032d-pruebas-seguridad-superadmin.sql
)

case "${1:-}" in
  construir) PASOS=("${CONSTRUIR[@]}") ;;
  pruebas)   PASOS=("${PRUEBAS[@]}") ;;
  *) echo "uso: $0 construir|pruebas" >&2; exit 2 ;;
esac

n=0
for paso in "${PASOS[@]}"; do
  n=$((n + 1))
  usuario="${paso%%:*}"; archivo="${paso#*:}"
  echo "=== [$n/${#PASOS[@]}] $archivo como $usuario"
  inicio=$(date +%s)
  make --no-print-directory adb-sql AS="$usuario" FILE="$archivo"
  echo "=== ok ($(( $(date +%s) - inicio ))s)"
done
echo "=== $1: ${#PASOS[@]} pasos sin error"
