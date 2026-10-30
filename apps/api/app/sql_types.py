"""Dialect-neutral value helpers for repositories/mappers.

SQL Server (pyodbc) and Oracle (oracledb) return different Python types for
the same logical column (BIT vs NUMBER(1), DATE/TIME vs TIMESTAMP/VARCHAR2).
These helpers normalise them so mappers do not care which engine is in use.
"""

from __future__ import annotations

from datetime import date, datetime, time
from decimal import Decimal
from typing import Any


def as_bool(value: Any) -> bool:
    """BIT (bool/int) or NUMBER(1) (int/Decimal/str '0'/'1') -> bool. None -> False."""
    if value is None:
        return False
    if isinstance(value, str):
        return value.strip().lower() in {"1", "true", "t", "y"}
    return bool(value)


def as_date(value: Any) -> date | None:
    """date, datetime or ISO string -> date. None passes through."""
    if value is None:
        return None
    if isinstance(value, datetime):
        return value.date()
    if isinstance(value, date):
        return value
    return date.fromisoformat(str(value).strip()[:10])


def as_time(value: Any) -> time | None:
    """time, datetime or 'HH:MM' / 'HH:MM:SS' string -> time. None passes through."""
    if value is None:
        return None
    if isinstance(value, datetime):
        return value.time()
    if isinstance(value, time):
        return value
    text = str(value).strip()
    if len(text) == 5:
        text += ":00"
    return time.fromisoformat(text)


def time_param(value: time) -> str | time:
    """TIME query parameter: 'HH:MM' for Oracle (VARCHAR2(5)), `time` for SQL Server."""
    from app.db import dialect

    if dialect() == "oracle":
        return value.strftime("%H:%M")
    return value


def to_decimal(value: Any) -> Decimal | None:
    """int/float/Decimal/str -> Decimal (floats go through str to avoid noise)."""
    if value is None:
        return None
    if isinstance(value, Decimal):
        return value
    return Decimal(str(value))
