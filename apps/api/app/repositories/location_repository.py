from __future__ import annotations

from typing import Any

from app.db import DbConnection, execute, insert_returning_id, query_view, utc_now


class LocationRepository:
    """localidades. No stored procedure exists for this table - every write
    here is a direct parameterized statement, per the WP7b brief."""

    def __init__(self, conn: DbConnection) -> None:
        self._conn = conn

    # direcciones is a reutilizable catalog (provincia/canton/distrito/
    # codigo_postal) but, per the WP7c decision, localidades treats it as
    # append-only: every create/address-update INSERTs a fresh direcciones
    # row and points localidades.direccion_id at it. No matching/dedup.
    _SELECT_SQL = (
        "SELECT l.*, d.provincia, d.canton, d.distrito, d.codigo_postal, lt.telefono "
        "FROM localidades l "
        "JOIN direcciones d ON d.direccion_id = l.direccion_id "
        "OUTER APPLY ("
        "    SELECT t.telefono "
        "    FROM localidades_telefonos t "
        "    WHERE t.localidad_id = l.localidad_id "
        "    ORDER BY t.localidad_telefono_id OFFSET 0 ROWS FETCH NEXT 1 ROWS ONLY"
        ") lt "
    )

    def create(
        self,
        *,
        tenant_id: int,
        name: str,
        provincia: str,
        canton: str,
        distrito: str,
        codigo_postal: str,
        phone: str | None,
        is_main: bool,
    ) -> dict[str, Any]:
        """WP7b correction: the real column is `principal` (the WP5 stub
        wrote `es_principal`, which does not exist - see
        docs/rename-map.csv).

        WP7c: `localidades` no longer has `direccion`/`telefono` columns -
        the territorial division lives in the `direcciones` catalog
        (direccion_id FK) and the phone in the 1:N `localidades_telefonos`
        table. Mirrors the insert-parent/get-id/insert-children pattern used
        by sp_crear_dueno/sp_crear_cliente in database/scripts/04-procedures.sql,
        translated to pyodbc since no stored procedure exists for this table.
        """
        try:
            direccion_id = insert_returning_id(
                self._conn,
                "direcciones",
                {
                    "provincia": provincia,
                    "canton": canton,
                    "distrito": distrito,
                    "codigo_postal": codigo_postal,
                },
                "direccion_id",
            )
            location_id = insert_returning_id(
                self._conn,
                "localidades",
                {
                    "dominio_id": tenant_id,
                    "direccion_id": direccion_id,
                    "nombre": name,
                    "principal": int(is_main),
                },
                "localidad_id",
            )

            if phone:
                execute(
                    self._conn,
                    "INSERT INTO localidades_telefonos (localidad_id, telefono) VALUES (?, ?)",
                    [location_id, phone],
                )

            self._conn.commit()
        except Exception:
            self._conn.rollback()
            raise

        return self.get_by_id(tenant_id, location_id) or {}

    def get_by_id(self, tenant_id: int, location_id: int) -> dict[str, Any] | None:
        sql = self._SELECT_SQL + "WHERE l.dominio_id = ? AND l.localidad_id = ?"
        rows = query_view(self._conn, sql, [tenant_id, location_id])
        return rows[0] if rows else None

    def list_by_tenant(
        self, tenant_id: int, *, page: int, page_size: int
    ) -> tuple[list[dict[str, Any]], int]:
        """WP7b correction: the real active-flag column is `activo` (the WP5
        stub filtered on the non-existent `esta_activo`)."""
        total_rows = query_view(
            self._conn,
            "SELECT COUNT(*) AS total FROM localidades WHERE dominio_id = ? AND activo = 1",
            [tenant_id],
        )
        total = int(total_rows[0]["total"]) if total_rows else 0
        sql = (
            self._SELECT_SQL + "WHERE l.dominio_id = ? AND l.activo = 1 "
            "ORDER BY l.nombre, l.localidad_id OFFSET ? ROWS FETCH NEXT ? ROWS ONLY"
        )
        rows = query_view(self._conn, sql, [tenant_id, (page - 1) * page_size, page_size])
        return rows, total

    def update(
        self,
        tenant_id: int,
        location_id: int,
        *,
        name: str | None = None,
        provincia: str | None = None,
        canton: str | None = None,
        distrito: str | None = None,
        codigo_postal: str | None = None,
        phone: str | None = None,
        is_main: bool | None = None,
        is_active: bool | None = None,
    ) -> dict[str, Any] | None:
        """PATCH /locations/{id} and the soft DELETE (is_active=False) both
        go through this dynamic UPDATE - same COALESCE-by-omission pattern
        as app.repositories.tenant_repository.update_tenant.

        WP7c: address fields (provincia/canton/distrito/codigo_postal) no
        longer live on `localidades` directly. `direcciones` is append-only
        (per the WP7c decision - no dedup), so any address-field change
        INSERTs a brand-new `direcciones` row (merged with the current
        values for the fields left unset) and repoints
        `localidades.direccion_id` at it. Phone is upserted into
        `localidades_telefonos`: the oldest existing row is updated in
        place, else one is inserted.
        """
        columns: dict[str, Any] = {}
        if name is not None:
            columns["nombre"] = name
        if is_main is not None:
            columns["principal"] = int(is_main)
        if is_active is not None:
            columns["activo"] = int(is_active)

        address_changed = any(
            value is not None for value in (provincia, canton, distrito, codigo_postal)
        )

        try:
            if address_changed:
                current = self.get_by_id(tenant_id, location_id)
                if current is None:
                    return None
                columns["direccion_id"] = insert_returning_id(
                    self._conn,
                    "direcciones",
                    {
                        "provincia": provincia if provincia is not None else current["provincia"],
                        "canton": canton if canton is not None else current["canton"],
                        "distrito": distrito if distrito is not None else current["distrito"],
                        "codigo_postal": (
                            codigo_postal if codigo_postal is not None else current["codigo_postal"]
                        ),
                    },
                    "direccion_id",
                )

            if columns:
                set_clause = ", ".join(f"{column} = ?" for column in columns)
                sql = (
                    f"UPDATE localidades SET {set_clause}, actualizado_en = ? "
                    "WHERE dominio_id = ? AND localidad_id = ?"
                )
                execute(
                    self._conn,
                    sql,
                    [*columns.values(), utc_now(), tenant_id, location_id],
                )

            if phone is not None:
                self._upsert_phone(location_id, phone)

            self._conn.commit()
        except Exception:
            self._conn.rollback()
            raise

        return self.get_by_id(tenant_id, location_id)

    def _upsert_phone(self, location_id: int, phone: str) -> None:
        """Same 1:N upsert shape other repositories use for their own
        *_telefonos child tables: update the oldest existing row if one
        exists, else insert a new one."""
        existing = query_view(
            self._conn,
            "SELECT localidad_telefono_id FROM localidades_telefonos "
            "WHERE localidad_id = ? ORDER BY localidad_telefono_id "
            "OFFSET 0 ROWS FETCH NEXT 1 ROWS ONLY",
            [location_id],
        )
        if existing:
            execute(
                self._conn,
                "UPDATE localidades_telefonos SET telefono = ? WHERE localidad_telefono_id = ?",
                [phone, existing[0]["localidad_telefono_id"]],
            )
        else:
            execute(
                self._conn,
                "INSERT INTO localidades_telefonos (localidad_id, telefono) VALUES (?, ?)",
                [location_id, phone],
            )
