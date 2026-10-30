"""Synchronous DB access layer (SQL Server via pyodbc, Oracle via oracledb).

DB_DIALECT selects the engine; each driver is imported lazily so the app boots
even when the other one is not installed. Repositories write neutral SQL with
`?` positional placeholders; for Oracle they are translated to `:1..:n`.
Rows always come back as dicts with lowercase keys.

Legacy notes (SQL Server layer):

Design: one pyodbc connection per request (see get_db dependency in deps.py),
relying on pyodbc's own connection pooling (pyodbc.pooling = True) plus
FastAPI's threadpool for sync endpoints/dependencies. No ORM, no async
DB drivers.

exec_sp / query_view both return list[dict[str, Any]] built from
cursor.description, so callers (repositories) never touch pyodbc row objects
directly.

WP6 adjustments (documented per the WP6 brief - "ajustalo solo si un helper
te queda corto"):

  * Every call now emits one "sql call" log line (request_id is picked up
    automatically by RequestIdFilter/the request_id contextvar) carrying
    `sp` (procedure/view label) and `duration_ms`, via `_log_call`.
  * Added `exec_sp_output`: none of the SPs this WP needs
    (sp_crear_reservacion, sp_crear_bloque_disponibilidad, ...) do a final
    SELECT - they only set a single `OUTPUT` parameter (e.g.
    `@reserva_id INT OUTPUT`). Plain `exec_sp` has no way to read that back
    (cursor.description is None with no result set), so this issues the EXEC
    plus a trailing `SELECT` of a batch-local variable in one round trip.
  * `query_view` gained an optional `label` kwarg purely for logging (it
    never calls a stored procedure, so there is no `name` to log otherwise).
"""

from __future__ import annotations

import logging
import re
import threading
import time
from collections.abc import Generator, Mapping, Sequence
from datetime import UTC, datetime
from typing import Any

from app.config import Settings, get_settings

logger = logging.getLogger("app.db")

# Connection type exposed to the rest of the app (pyodbc.Connection or
# oracledb.Connection). Repos and deps never import a driver directly.
DbConnection = Any

_IDENT_RE = re.compile(r"^[A-Za-z_][A-Za-z0-9_$]*$")
_SQL_TYPES_TO_PY: dict[str, type] = {"INT": int, "BIGINT": int, "SMALLINT": int, "TINYINT": int}


def dialect() -> str:
    """Active dialect: "sqlserver" or "oracle"."""
    return get_settings().db_dialect


def scalar_fn(name: str) -> str:
    """Qualified name of a scalar UDF for SQL text.

    SQL Server requires the schema prefix on scalar functions (`dbo.fn_x`);
    Oracle resolves them through CURRENT_SCHEMA without a prefix.
    """
    return name if dialect() == "oracle" else f"dbo.{name}"


def utc_now() -> datetime:
    """Naive UTC datetime, to pass as a parameter instead of SYSUTCDATETIME()."""
    return datetime.now(UTC).replace(tzinfo=None)


def _check_ident(name: str) -> str:
    if not _IDENT_RE.match(name):
        raise ValueError(f"invalid SQL identifier: {name!r}")
    return name


def _norm_param(value: Any) -> Any:
    return int(value) if isinstance(value, bool) else value


def _norm_params(params: Sequence[Any] | None) -> list[Any]:
    return [_norm_param(p) for p in params] if params else []


def translate_placeholders(sql: str) -> str:
    """Rewrites positional `?` into Oracle `:1..:n`, skipping single-quoted literals."""
    out: list[str] = []
    in_quote = False
    n = 0
    for ch in sql:
        if ch == "'":
            in_quote = not in_quote
            out.append(ch)
        elif ch == "?" and not in_quote:
            n += 1
            out.append(f":{n}")
        else:
            out.append(ch)
    return "".join(out)


def build_sp_call(name: str, params: Mapping[str, Any]) -> str:
    """Oracle block for a procedure whose PL/SQL params are `p_<key>`."""
    _check_ident(name)
    args = ", ".join(f"p_{_check_ident(k)} => :{k}" for k in params)
    return f"BEGIN {name}({args}); END;"


def build_sp_output_call(name: str, params: Mapping[str, Any], output_param: str) -> str:
    _check_ident(name)
    _check_ident(output_param)
    parts = [f"p_{_check_ident(k)} => :{k}" for k in params]
    parts.append(f"p_{output_param} => :{output_param}")
    return f"BEGIN {name}({', '.join(parts)}); END;"


def build_insert_returning(table: str, columns: Sequence[str], id_col: str, *, oracle: bool) -> str:
    _check_ident(table)
    _check_ident(id_col)
    cols = ", ".join(_check_ident(c) for c in columns)
    if oracle:
        binds = ", ".join(f":v{i}" for i in range(1, len(columns) + 1))
        return f"INSERT INTO {table} ({cols}) VALUES ({binds}) RETURNING {id_col} INTO :rid"
    marks = ", ".join("?" for _ in columns)
    return f"INSERT INTO {table} ({cols}) OUTPUT INSERTED.{id_col} VALUES ({marks})"


class ConnectionFactory:
    """Builds DB connections from Settings. One instance is created at app
    startup and handed to the get_db dependency. The Oracle pool is created
    lazily on first use (once), so the app boots without a reachable DB."""

    def __init__(self, settings: Settings) -> None:
        self._settings = settings
        self._pool: Any = None
        self._lock = threading.Lock()

    def _oracle_pool(self) -> Any:
        if self._pool is not None:
            return self._pool
        with self._lock:
            if self._pool is None:
                self._pool = self._create_oracle_pool()
        return self._pool

    def _create_oracle_pool(self) -> Any:
        import oracledb

        s = self._settings
        schema = _check_ident(s.oracle_schema)
        oracledb.defaults.fetch_lobs = False

        def _init_session(connection: Any, requested_tag: str | None) -> None:
            with connection.cursor() as cur:
                cur.execute(f"ALTER SESSION SET CURRENT_SCHEMA = {schema}")
                cur.execute("ALTER SESSION SET TIME_ZONE = '+00:00'")

        kwargs: dict[str, Any] = {
            "user": s.oracle_user,
            "password": s.oracle_password,
            "dsn": s.oracle_dsn,
            "min": s.oracle_pool_min,
            "max": s.oracle_pool_max,
            "increment": 1,
            "session_callback": _init_session,
        }
        if s.oracle_wallet_dir:
            kwargs["config_dir"] = s.oracle_wallet_dir
            kwargs["wallet_location"] = s.oracle_wallet_dir
            if s.oracle_wallet_password:
                kwargs["wallet_password"] = s.oracle_wallet_password
        pool = oracledb.create_pool(**kwargs)
        logger.info(
            "oracle pool created",
            extra={
                "dsn": s.oracle_dsn,
                "user": s.oracle_user,
                "schema": schema,
                "wallet": bool(s.oracle_wallet_dir),
            },
        )
        return pool

    def new_connection(self) -> DbConnection:
        if self._settings.db_dialect == "oracle":
            return self._oracle_pool().acquire()
        import pyodbc

        pyodbc.pooling = True
        return pyodbc.connect(self._settings.connection_string, autocommit=False)

    def ping(self) -> bool:
        """Used by GET /ready. Returns True if the trivial SELECT succeeds."""
        conn = self.new_connection()
        try:
            cursor = conn.cursor()
            cursor.execute(
                "SELECT 1 FROM DUAL" if self._settings.db_dialect == "oracle" else "SELECT 1"
            )
            cursor.fetchone()
            return True
        finally:
            conn.close()


def get_connection(factory: ConnectionFactory) -> Generator[DbConnection, None, None]:
    """Context-managed connection lifecycle for a single request."""
    conn = factory.new_connection()
    try:
        yield conn
    finally:
        conn.close()


def _rows_to_dicts(cursor: Any) -> list[dict[str, Any]]:
    if cursor.description is None:
        return []
    columns = [col[0].lower() for col in cursor.description]
    return [dict(zip(columns, row, strict=True)) for row in cursor.fetchall()]


def exec_sp(
    conn: DbConnection,
    name: str,
    params: Mapping[str, Any] | None = None,
) -> list[dict[str, Any]]:
    """Executes a stored procedure by name with named parameters and returns
    its result set (if any) as a list of dicts. Commits on success.

    Oracle: `BEGIN name(p_<key> => :<key>, ...); END;` (no result set -> []).
    `name` must always be a fixed string literal - never build it from user input.
    """
    params = params or {}
    cursor = conn.cursor()
    started = time.perf_counter()
    try:
        if dialect() == "oracle":
            cursor.execute(
                build_sp_call(name, params), {k: _norm_param(v) for k, v in params.items()}
            )
            rows: list[dict[str, Any]] = []
        else:
            placeholders = ", ".join(f"@{key}=?" for key in params)
            sql = f"EXEC {name} {placeholders}".strip()
            cursor.execute(sql, list(params.values()))
            rows = _rows_to_dicts(cursor)
        conn.commit()
        _log_call(name, started, status="ok")
        return rows
    except Exception:
        conn.rollback()
        _log_call(name, started, status="error")
        raise
    finally:
        cursor.close()


def exec_sp_output(
    conn: DbConnection,
    name: str,
    params: Mapping[str, Any],
    *,
    output_param: str,
    output_sql_type: str = "INT",
) -> Any:
    """Executes a stored procedure that reports its result through a single
    OUTPUT parameter and returns that scalar. Commits on success.

    SQL Server: DECLARE @out <type>; EXEC sp ..., @output_param=@out OUTPUT;
    SELECT @out AS output_param;  (one round trip).
    Oracle: named binds plus a `cursor.var` for the OUT parameter.
    """
    cursor = conn.cursor()
    started = time.perf_counter()
    try:
        if dialect() == "oracle":
            out_var = cursor.var(_SQL_TYPES_TO_PY.get(output_sql_type.upper(), str))
            binds = {k: _norm_param(v) for k, v in params.items()}
            binds[output_param] = out_var
            cursor.execute(build_sp_output_call(name, params, output_param), binds)
            result = out_var.getvalue()
            if isinstance(result, list):
                result = result[0] if result else None
        else:
            input_placeholders = ", ".join(f"@{key}=?" for key in params)
            output_assignment = f"@{output_param}=@out OUTPUT"
            exec_args = ", ".join(part for part in (input_placeholders, output_assignment) if part)
            sql = (
                f"DECLARE @out {output_sql_type}; "
                f"EXEC {name} {exec_args}; "
                f"SELECT @out AS {output_param};"
            )
            cursor.execute(sql, list(params.values()))
            rows = _rows_to_dicts(cursor)
            result = rows[0][output_param] if rows else None
        conn.commit()
        _log_call(name, started, status="ok")
        return result
    except Exception:
        conn.rollback()
        _log_call(name, started, status="error")
        raise
    finally:
        cursor.close()


def query_view(
    conn: DbConnection,
    sql: str,
    params: Sequence[Any] | None = None,
    *,
    label: str | None = None,
) -> list[dict[str, Any]]:
    """Executes a parameterized SELECT (`?` placeholders) and returns the
    result set as a list of dicts with lowercase keys. Never commits.

    `label` identifies the view/table purely for the "sql call" log line.
    """
    cursor = conn.cursor()
    started = time.perf_counter()
    tag = label or "query_view"
    try:
        if dialect() == "oracle":
            sql = translate_placeholders(sql)
        cursor.execute(sql, _norm_params(params))
        rows = _rows_to_dicts(cursor)
        _log_call(tag, started, status="ok")
        return rows
    except Exception:
        _log_call(tag, started, status="error")
        raise
    finally:
        cursor.close()


def execute(conn: DbConnection, sql: str, params: Sequence[Any] | None = None) -> int:
    """Runs an inline UPDATE/DELETE/INSERT (`?` placeholders) and returns the
    rowcount. Does NOT commit: the caller decides."""
    cursor = conn.cursor()
    started = time.perf_counter()
    try:
        if dialect() == "oracle":
            sql = translate_placeholders(sql)
        cursor.execute(sql, _norm_params(params))
        count = int(cursor.rowcount)
        _log_call("execute", started, status="ok")
        return count
    except Exception:
        _log_call("execute", started, status="error")
        raise
    finally:
        cursor.close()


def insert_returning_id(
    conn: DbConnection, table: str, values: Mapping[str, Any], id_col: str
) -> int:
    """INSERT one row and return its generated id. Does NOT commit."""
    columns = list(values)
    params = [_norm_param(v) for v in values.values()]
    cursor = conn.cursor()
    started = time.perf_counter()
    try:
        if dialect() == "oracle":
            rid = cursor.var(int)
            binds: dict[str, Any] = {f"v{i}": v for i, v in enumerate(params, start=1)}
            binds["rid"] = rid
            cursor.execute(build_insert_returning(table, columns, id_col, oracle=True), binds)
            value = rid.getvalue()
            new_id = value[0] if isinstance(value, list) else value
        else:
            cursor.execute(build_insert_returning(table, columns, id_col, oracle=False), params)
            new_id = cursor.fetchone()[0]
        _log_call(f"insert:{table}", started, status="ok")
        return int(new_id)
    except Exception:
        _log_call(f"insert:{table}", started, status="error")
        raise
    finally:
        cursor.close()


def _log_call(sp: str, started: float, *, status: str) -> None:
    duration_ms = int((time.perf_counter() - started) * 1000)
    logger.info(
        "sql call",
        extra={"sp": sp, "duration_ms": duration_ms, "status": status},
    )
