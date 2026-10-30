from __future__ import annotations

from datetime import time
from typing import Any, TypedDict

from app.db import DbConnection, execute, query_view
from app.sql_types import time_param


class BusinessHourInput(TypedDict):
    day_of_week: int
    open_time: time | None
    close_time: time | None
    is_closed: bool


class BusinessHoursRepository:
    """horarios. No stored procedure exists for this table - PUT
    /business-hours replaces one location's entire weekly set inside a
    single DELETE + INSERT transaction, per the WP7b brief."""

    def __init__(self, conn: DbConnection) -> None:
        self._conn = conn

    def list_by_tenant(
        self, tenant_id: int, *, location_id: int | None = None
    ) -> list[dict[str, Any]]:
        conditions = ["dominio_id = ?"]
        params: list[Any] = [tenant_id]
        if location_id is not None:
            conditions.append("localidad_id = ?")
            params.append(location_id)
        sql = (
            f"SELECT * FROM horarios WHERE {' AND '.join(conditions)} "
            "ORDER BY localidad_id, dia_semana"
        )
        return query_view(self._conn, sql, params)

    def replace_week(
        self, tenant_id: int, location_id: int, hours: list[BusinessHourInput]
    ) -> list[dict[str, Any]]:
        """Deletes the previous weekly set for this location, then inserts
        the new one - all in one transaction (single commit/rollback pair),
        per the WP7b brief ("DELETE del set previo + INSERTs")."""
        try:
            execute(
                self._conn,
                "DELETE FROM horarios WHERE dominio_id = ? AND localidad_id = ?",
                [tenant_id, location_id],
            )
            for item in hours:
                open_time = item["open_time"]
                close_time = item["close_time"]
                execute(
                    self._conn,
                    "INSERT INTO horarios "
                    "(dominio_id, localidad_id, dia_semana, hora_apertura, hora_cerrado, cerrado) "
                    "VALUES (?, ?, ?, ?, ?, ?)",
                    [
                        tenant_id,
                        location_id,
                        item["day_of_week"],
                        time_param(open_time) if open_time is not None else None,
                        time_param(close_time) if close_time is not None else None,
                        1 if item["is_closed"] else 0,
                    ],
                )
            self._conn.commit()
        except Exception:
            self._conn.rollback()
            raise

        return self.list_by_tenant(tenant_id, location_id=location_id)
