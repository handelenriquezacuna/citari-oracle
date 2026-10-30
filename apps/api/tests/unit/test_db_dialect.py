"""Dialect helpers in app.db / app.sql_types (no real DB needed)."""

from __future__ import annotations

from datetime import date, datetime, time
from decimal import Decimal
from typing import Any

import pytest

import app.db as db
from app import sql_types


class FakeVar:
    def __init__(self, value: Any = 7) -> None:
        self.value = value

    def getvalue(self) -> Any:
        return self.value


class FakeCursor:
    def __init__(self, description: Any = None, rows: list[tuple] | None = None) -> None:
        self.description = description
        self._rows = rows or []
        self.executed: list[tuple[str, Any]] = []
        self.rowcount = 3
        self.var_type: Any = None
        self.out = FakeVar()

    def execute(self, sql: str, params: Any = None) -> None:
        self.executed.append((sql, params))

    def fetchall(self) -> list[tuple]:
        return self._rows

    def fetchone(self) -> tuple | None:
        return self._rows[0] if self._rows else None

    def var(self, typ: Any) -> FakeVar:
        self.var_type = typ
        return self.out

    def close(self) -> None:
        pass


class FakeConn:
    def __init__(self, cursor: FakeCursor) -> None:
        self.cur = cursor
        self.commits = 0
        self.rollbacks = 0

    def cursor(self) -> FakeCursor:
        return self.cur

    def commit(self) -> None:
        self.commits += 1

    def rollback(self) -> None:
        self.rollbacks += 1


@pytest.fixture
def oracle(monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setattr(db, "dialect", lambda: "oracle")


@pytest.fixture
def sqlserver(monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setattr(db, "dialect", lambda: "sqlserver")


def test_translate_placeholders_basic() -> None:
    assert db.translate_placeholders("a = ? AND b = ?") == "a = :1 AND b = :2"


def test_translate_placeholders_skips_quoted_literals() -> None:
    sql = "SELECT '?' FROM t WHERE x = ? AND y = 'it''s ?' AND z = ?"
    assert (
        db.translate_placeholders(sql)
        == "SELECT '?' FROM t WHERE x = :1 AND y = 'it''s ?' AND z = :2"
    )


def test_query_view_oracle_lowercases_keys_and_converts_bool(oracle: None) -> None:
    cur = FakeCursor(description=[("DUENO_ID",), ("NOMBRE",)], rows=[(1, "x")])
    rows = db.query_view(FakeConn(cur), "SELECT * FROM t WHERE a = ? AND b = ?", [True, 5])
    assert rows == [{"dueno_id": 1, "nombre": "x"}]
    assert cur.executed[0] == ("SELECT * FROM t WHERE a = :1 AND b = :2", [1, 5])


def test_query_view_sqlserver_keeps_sql(sqlserver: None) -> None:
    cur = FakeCursor(description=[("Id",)], rows=[(1,)])
    db.query_view(FakeConn(cur), "SELECT 1 WHERE a = ?", [2])
    assert cur.executed[0] == ("SELECT 1 WHERE a = ?", [2])


def test_build_sp_call_uses_p_prefix() -> None:
    assert db.build_sp_call("sp_x", {"a": 1, "b": 2}) == "BEGIN sp_x(p_a => :a, p_b => :b); END;"
    assert db.build_sp_call("sp_x", {}) == "BEGIN sp_x(); END;"


def test_build_sp_output_call() -> None:
    sql = db.build_sp_output_call("sp_x", {"a": 1}, "reserva_id")
    assert sql == "BEGIN sp_x(p_a => :a, p_reserva_id => :reserva_id); END;"


def test_build_rejects_bad_identifiers() -> None:
    with pytest.raises(ValueError):
        db.build_sp_call("sp_x; DROP", {})
    with pytest.raises(ValueError):
        db.build_sp_call("sp_x", {"a b": 1})


def test_exec_sp_oracle_commits_and_binds_by_name(oracle: None) -> None:
    cur = FakeCursor()
    conn = FakeConn(cur)
    assert db.exec_sp(conn, "sp_x", {"a": True, "b": "z"}) == []
    assert cur.executed[0] == ("BEGIN sp_x(p_a => :a, p_b => :b); END;", {"a": 1, "b": "z"})
    assert conn.commits == 1


def test_exec_sp_rolls_back_on_error(oracle: None) -> None:
    class Boom(FakeCursor):
        def execute(self, sql: str, params: Any = None) -> None:
            raise RuntimeError("x")

    conn = FakeConn(Boom())
    with pytest.raises(RuntimeError):
        db.exec_sp(conn, "sp_x", {"a": 1})
    assert conn.rollbacks == 1 and conn.commits == 0


def test_exec_sp_output_oracle(oracle: None) -> None:
    cur = FakeCursor()
    cur.out = FakeVar(42)
    conn = FakeConn(cur)
    result = db.exec_sp_output(conn, "sp_x", {"a": 1}, output_param="reserva_id")
    assert result == 42
    sql, binds = cur.executed[0]
    assert sql == "BEGIN sp_x(p_a => :a, p_reserva_id => :reserva_id); END;"
    assert binds["a"] == 1 and binds["reserva_id"] is cur.out
    assert cur.var_type is int
    assert conn.commits == 1


def test_exec_sp_output_sqlserver(sqlserver: None) -> None:
    cur = FakeCursor(description=[("reserva_id",)], rows=[(9,)])
    assert db.exec_sp_output(FakeConn(cur), "sp_x", {"a": 1}, output_param="reserva_id") == 9
    assert cur.executed[0][0] == (
        "DECLARE @out INT; EXEC sp_x @a=?, @reserva_id=@out OUTPUT; SELECT @out AS reserva_id;"
    )


def test_insert_returning_id_oracle(oracle: None) -> None:
    cur = FakeCursor()
    cur.out = FakeVar([11])
    conn = FakeConn(cur)
    new_id = db.insert_returning_id(conn, "ubicaciones", {"nombre": "A", "activo": True}, "id")
    assert new_id == 11
    sql, binds = cur.executed[0]
    assert sql == (
        "INSERT INTO ubicaciones (nombre, activo) VALUES (:v1, :v2) RETURNING id INTO :rid"
    )
    assert binds["v1"] == "A" and binds["v2"] == 1 and binds["rid"] is cur.out
    assert conn.commits == 0


def test_insert_returning_id_sqlserver(sqlserver: None) -> None:
    cur = FakeCursor(rows=[(5,)])
    assert db.insert_returning_id(FakeConn(cur), "t", {"a": 1, "b": 2}, "id") == 5
    assert cur.executed[0] == ("INSERT INTO t (a, b) OUTPUT INSERTED.id VALUES (?, ?)", [1, 2])


def test_execute_returns_rowcount_without_commit(oracle: None) -> None:
    cur = FakeCursor()
    conn = FakeConn(cur)
    assert db.execute(conn, "UPDATE t SET a = ? WHERE id = ?", [False, 3]) == 3
    assert cur.executed[0] == ("UPDATE t SET a = :1 WHERE id = :2", [0, 3])
    assert conn.commits == 0


def test_utc_now_is_naive() -> None:
    assert db.utc_now().tzinfo is None


def test_sql_types_helpers() -> None:
    assert sql_types.as_bool(1) is True
    assert sql_types.as_bool(Decimal("0")) is False
    assert sql_types.as_bool(None) is False
    assert sql_types.as_date(datetime(2026, 1, 2, 3)) == date(2026, 1, 2)
    assert sql_types.as_date("2026-01-02") == date(2026, 1, 2)
    assert sql_types.as_time("09:30") == time(9, 30)
    assert sql_types.as_time("09:30:15") == time(9, 30, 15)
    assert sql_types.as_time(datetime(2026, 1, 2, 8, 5)) == time(8, 5)
    assert sql_types.to_decimal(1.1) == Decimal("1.1")
    assert sql_types.to_decimal(None) is None


def test_time_param_per_dialect(monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setattr(db, "dialect", lambda: "oracle")
    assert sql_types.time_param(time(9, 5)) == "09:05"
    monkeypatch.setattr(db, "dialect", lambda: "sqlserver")
    assert sql_types.time_param(time(9, 5)) == time(9, 5)


def test_scalar_fn_prefix_depends_on_dialect(monkeypatch):
    from app import db

    monkeypatch.setattr(db, "dialect", lambda: "sqlserver")
    assert db.scalar_fn("fn_dominio_activo") == "dbo.fn_dominio_activo"
    monkeypatch.setattr(db, "dialect", lambda: "oracle")
    assert db.scalar_fn("fn_dominio_activo") == "fn_dominio_activo"
