"""Row from `bloques_de_disponibilidad` / vw_estado_disponibilidad ->
AvailabilityBlock contract.

Matches apps/frontend/types/availability.ts:
    { availabilityBlockId, blockDate, startTime, endTime, isReserved? }
"""

from __future__ import annotations

from typing import Any

from app.sql_types import as_bool, as_date, as_time


def map_availability_block(row: dict[str, Any]) -> dict[str, Any]:
    result: dict[str, Any] = {
        "availability_block_id": row["bloque_disponibilidad_id"],
        "block_date": as_date(row["fecha_bloque"]),
        "start_time": as_time(row["hora_inicio"]),
        "end_time": as_time(row["hora_fin"]),
    }
    if "esta_reservado" in row:
        result["is_reserved"] = as_bool(row["esta_reservado"])
    if "localidad_id" in row:
        result["location_id"] = row["localidad_id"]
    if "localidad_nombre" in row:
        result["location_name"] = row["localidad_nombre"]
    return result
