from __future__ import annotations

from datetime import date, datetime, time
from typing import Any

from app.db import DbConnection, exec_sp_output, execute, query_view, utc_now
from app.sql_types import as_date, as_time


class AvailabilityRepository:
    """bloques_de_disponibilidad / v_estado_disponibilidad."""

    def __init__(self, conn: DbConnection) -> None:
        self._conn = conn

    def create_block(
        self,
        *,
        tenant_id: int,
        location_id: int,
        block_date: date,
        start_time: time,
        end_time: time,
    ) -> int:
        """Correction (WP6): sp_crear_bloque_disponibilidad's parameters are
        `@fecha_de_bloque` / `@fecha_inicio` / `@fecha_final` (the latter two
        full DATETIME2, combining block_date with start/end_time), and it
        reports the new id via `@bloque_id OUTPUT` - see
        docs/sql-signatures.md #1. The WP5 stub used non-existent parameter
        names (`fecha_bloque`/`hora_inicio`/`hora_fin`) and never retrieved
        the OUTPUT value at all (exec_sp cannot - see app.db.exec_sp_output).
        Returns the new `bloque_id` (previously returned an always-empty
        dict). Used by /public and /track only indirectly, as the fixture
        that creates availability blocks for the integration tests.
        """
        start_dt = datetime.combine(block_date, start_time)
        end_dt = datetime.combine(block_date, end_time)
        return exec_sp_output(
            self._conn,
            "sp_crear_bloque_disponibilidad",
            {
                "dominio_id": tenant_id,
                "localidad_id": location_id,
                "fecha_de_bloque": block_date,
                "fecha_inicio": start_dt,
                "fecha_final": end_dt,
            },
            output_param="bloque_id",
        )

    # -- WP7b /availability-blocks (owner-authenticated) --------------------
    _OWNER_SELECT = (
        "SELECT "
        "bloque_id AS bloque_disponibilidad_id, "
        "fecha_de_bloque AS fecha_bloque, "
        "fecha_inicio AS fecha_inicio, "
        "fecha_final AS fecha_final, "
        "reservado AS esta_reservado, "
        "localidad_id AS localidad_id, "
        "localidad_nombre AS localidad_nombre "
        "FROM v_estado_disponibilidad"
    )

    @staticmethod
    def _derive_times(rows: list[dict[str, Any]]) -> list[dict[str, Any]]:
        """hora_inicio/hora_fin (the keys map_availability_block expects)
        derived in Python from the full timestamps - keeps the SQL
        dialect-neutral."""
        for row in rows:
            start = row.pop("fecha_inicio")
            end = row.pop("fecha_final")
            row["fecha_bloque"] = as_date(row["fecha_bloque"])
            row["hora_inicio"] = as_time(start)
            row["hora_fin"] = as_time(end)
        return rows

    def get_by_id(self, tenant_id: int, block_id: int) -> dict[str, Any] | None:
        sql = self._OWNER_SELECT + " WHERE dominio_id = ? AND bloque_id = ?"
        rows = self._derive_times(
            query_view(self._conn, sql, [tenant_id, block_id], label="v_estado_disponibilidad")
        )
        return rows[0] if rows else None

    def list_owner(
        self,
        tenant_id: int,
        *,
        page: int,
        page_size: int,
        block_date: date | None = None,
        location_id: int | None = None,
    ) -> tuple[list[dict[str, Any]], int]:
        """GET /availability-blocks: paginated, with optional ?date/
        ?locationId filters (WP7b brief).

        `bloque_activo = 1` excludes soft-deleted blocks (see `deactivate`) -
        without it, DELETE /availability-blocks/{id} would not actually
        remove the block from this listing (defect D1, test/e2e-backend-
        validation)."""
        conditions = ["dominio_id = ?", "bloque_activo = 1"]
        params: list[Any] = [tenant_id]
        if block_date is not None:
            conditions.append("fecha_de_bloque = ?")
            params.append(block_date)
        if location_id is not None:
            conditions.append("localidad_id = ?")
            params.append(location_id)
        where = " AND ".join(conditions)

        total_rows = query_view(
            self._conn,
            f"SELECT COUNT(*) AS total FROM v_estado_disponibilidad WHERE {where}",
            params,
            label="v_estado_disponibilidad",
        )
        total = int(total_rows[0]["total"]) if total_rows else 0

        sql = (
            self._OWNER_SELECT
            + f" WHERE {where} ORDER BY fecha_de_bloque, fecha_inicio, bloque_id "
            "OFFSET ? ROWS FETCH NEXT ? ROWS ONLY"
        )
        rows = query_view(
            self._conn,
            sql,
            [*params, (page - 1) * page_size, page_size],
            label="v_estado_disponibilidad",
        )
        return self._derive_times(rows), total

    def deactivate(self, tenant_id: int, block_id: int) -> None:
        """Soft delete: activo = 0. No SP exists for this - callers must
        have already checked for an active reservation (see
        app.services.availability_service.AvailabilityService.delete_block)
        since this table has no CHECK against that on its own."""
        try:
            execute(
                self._conn,
                "UPDATE bloques_de_disponibilidad SET activo = 0, actualizado_en = ? "
                "WHERE dominio_id = ? AND bloque_disponibilidad_id = ?",
                [utc_now(), tenant_id, block_id],
            )
            self._conn.commit()
        except Exception:
            self._conn.rollback()
            raise

    def list_public(
        self,
        slug: str,
        *,
        block_date: date | None = None,
        location_id: int | None = None,
        min_duration_minutes: int | None = None,
    ) -> list[dict[str, Any]]:
        """GET /public/{slug}/availability (WP6). Correction: the WP5 stub
        filtered on `slug`/`fecha_bloque` - v_estado_disponibilidad has
        neither column (the real names are `dominio_slug`/`fecha_de_bloque`,
        docs/sql-signatures.md #2) - and never restricted to free blocks.
        Rewritten to require `bloque_activo = 1 AND reservado = 0` (the WP6
        brief's criterion for "available"), apply the optional date/location
        filters, and alias the view's real columns into the intermediate row
        shape app.mappers.availability_mapper.map_availability_block expects
        (bloque_disponibilidad_id/fecha_bloque/hora_inicio/hora_fin/
        esta_reservado - locked by tests/unit/test_mappers.py). Since this
        query already filters reservado = 0, `esta_reservado` always comes
        back 0/false here, which is exactly the "isReserved siempre false
        aqui" rule from the WP6 brief.
        """
        conditions = [
            "dominio_slug = ?",
            "bloque_activo = 1",
            "reservado = 0",
            "fecha_inicio > ?",
        ]
        params: list[Any] = [slug, utc_now()]
        if block_date is not None:
            conditions.append("fecha_de_bloque = ?")
            params.append(block_date)
        if location_id is not None:
            conditions.append("localidad_id = ?")
            params.append(location_id)

        sql = (
            "SELECT "
            "bloque_id AS bloque_disponibilidad_id, "
            "fecha_de_bloque AS fecha_bloque, "
            "fecha_inicio AS fecha_inicio, "
            "fecha_final AS fecha_final, "
            "reservado AS esta_reservado, "
            "localidad_id, "
            "localidad_nombre "
            "FROM v_estado_disponibilidad "
            "WHERE " + " AND ".join(conditions) + " "
            "ORDER BY fecha_de_bloque, fecha_inicio"
        )
        rows = query_view(self._conn, sql, params, label="v_estado_disponibilidad")
        if min_duration_minutes is not None:
            rows = [
                r
                for r in rows
                if (r["fecha_final"] - r["fecha_inicio"]).total_seconds() / 60
                >= min_duration_minutes
            ]
        return self._derive_times(rows)

    def get_service_duration(self, slug: str, service_id: int) -> int | None:
        rows = query_view(
            self._conn,
            "SELECT duracion_minutos FROM v_servicios_publicos "
            "WHERE dominio_slug = ? AND servicio_id = ?",
            [slug, service_id],
            label="v_servicios_publicos",
        )
        return int(rows[0]["duracion_minutos"]) if rows else None
