# Citari - targets de desarrollo y validacion
# Requisitos: Docker Desktop, python3. Todo corre desde la raiz del repo.

VENV := apps/api/.venv
PYTEST := $(VENV)/bin/pytest

.PHONY: up down venv test-unit test-integration test-e2e reports adb-ping adb-init adb-check adb-up adb-down adb-logs test-e2e-adb adb-wallet-pem adb-sql adb-entrega-final adb-pruebas-final

up:
	docker compose up -d --build db db-init api
	@until curl -sf localhost:8000/ready > /dev/null; do sleep 2; done
	@echo "stack listo: API en :8000, DB citari en :11433"

down:
	docker compose down

venv:
	@test -x $(PYTEST) || (cd apps/api && python3 -m venv .venv && .venv/bin/pip install -q -e ".[dev]")

test-unit: venv
	$(PYTEST) apps/api/tests/unit -q

# Requiere SQL Server con schema (el job de CI usa su propio service container;
# local: correr dentro del contenedor api por el driver ODBC, ver apps/api/README.md)
test-integration: venv
	$(PYTEST) apps/api/tests/integration -q

# Validacion E2E caja negra contra la API real (stack debe estar arriba: make up)
test-e2e: venv
	$(PYTEST) tests/e2e -q

reports:
	@ls -la tests/reports/ 2>/dev/null || echo "sin reportes aun"

# --- Oracle Autonomous Database (OCI) con wallet: ver docs/infra-adb-citarioracle.md ---
# Requiere .secrets/oracle-wallet/ (wallet descomprimido) y .secrets/adb.env.
ADB := docker compose -f docker-compose.yml -f docker-compose.adb.yml
# --profile tools es obligatorio en `run`: sin el, Compose 2.34 no inyecta env_file al servicio con perfil.
ADB_TOOLS := $(ADB) --profile tools
# Puerto del host para la API (si 8000 esta ocupado, definir API_PORT en .env).
API_PORT ?= $(or $(shell grep -s '^API_PORT=' .env | cut -d= -f2),8000)

adb-ping:
	$(ADB_TOOLS) run --rm adb-init ping

adb-init:
	$(ADB_TOOLS) run --rm adb-init init

adb-check:
	$(ADB_TOOLS) run --rm adb-init check

adb-up:
	$(ADB) up -d --build api web
	@until curl -sf localhost:$(API_PORT)/ready > /dev/null; do sleep 2; done
	@echo "stack listo contra ADB: web en :3000, API en :$(API_PORT) (docs en /docs)"

# Plan B si no se conoce la contraseña del wallet: ewallet.pem sin cifrar desde cwallet.sso.
# Respalda el original como ewallet.pem.cifrado (una sola vez).
adb-wallet-pem:
	@W=.secrets/oracle-wallet; [ -f $$W/ewallet.pem.cifrado ] || cp -p $$W/ewallet.pem $$W/ewallet.pem.cifrado
	docker run --rm --entrypoint /bin/bash -v "$(CURDIR)/.secrets/oracle-wallet:/wallet" \
	  -v "$(CURDIR)/database/oracle/api-dev/adb:/tool:ro" container-registry.oracle.com/database/sqlcl:latest \
	  -c 'cd /tmp && java -cp "/opt/oracle/sqlcl/lib/*" /tool/SsoToPem.java /wallet /tmp/out.pem && cat /tmp/out.pem > /wallet/ewallet.pem'
	@chmod 600 .secrets/oracle-wallet/ewallet.pem; grep -c 'BEGIN PRIVATE KEY' .secrets/oracle-wallet/ewallet.pem >/dev/null && echo "ewallet.pem sin contraseña listo; deje ORACLE_WALLET_PASSWORD vacio"

# Ejecuta un script de database/oracle como un usuario: make adb-sql AS=ADMIN FILE=00-admin/001-perfiles.sql
adb-sql:
	@test -n "$(AS)" -a -n "$(FILE)" || (echo "uso: make adb-sql AS=<ADMIN|CITARI|USR_...> FILE=<ruta bajo database/oracle>" && exit 2)
	$(ADB_TOOLS) run --rm adb-init run $(AS) $(FILE)

# Entrega final SC-503, todo de cero y en orden (P0 a P4). DESTRUCTIVO: recarga las 24 tablas.
adb-entrega-final:
	@test "$(CONFIRMAR)" = si || (echo "Recarga las tablas de CITARI. Ejecute: make adb-entrega-final CONFIRMAR=si" && exit 2)
	$(MAKE) --no-print-directory adb-init
	bash database/oracle/entrega-final.sh construir

# Pruebas de permisos (P1) y de seguridad (P2) sobre lo construido.
adb-pruebas-final:
	bash database/oracle/entrega-final.sh pruebas

adb-down:
	$(ADB) down

adb-logs:
	$(ADB) logs -f api

# Suite pytest caja negra contra la API levantada con adb-up (lecturas de verificacion en ADB).
test-e2e-adb: venv
	E2E_DB=oracle E2E_API_BASE=http://localhost:$(API_PORT) $(PYTEST) tests/e2e -q
