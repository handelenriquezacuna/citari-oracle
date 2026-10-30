"""Business-hours schemas (horarios). No dedicated frontend/types file yet."""

from __future__ import annotations

from datetime import time

from pydantic import Field, model_validator

from app.schemas.common import CamelModel


class BusinessHourResponse(CamelModel):
    business_hour_id: int
    location_id: int
    day_of_week: int
    open_time: time | None = None
    close_time: time | None = None
    is_closed: bool = False


class BusinessHourItem(CamelModel):
    """One day's row within a PUT /business-hours full-week replacement."""

    day_of_week: int = Field(ge=0, le=6)  # 0=Domingo .. 6=Sabado
    open_time: time | None = None
    close_time: time | None = None
    is_closed: bool = False

    @model_validator(mode="after")
    def _check_times(self) -> BusinessHourItem:
        if self.is_closed:
            # un dia cerrado no guarda horas
            self.open_time = None
            self.close_time = None
        elif self.open_time is None or self.close_time is None:
            raise ValueError("Un dia abierto necesita hora de apertura y de cierre.")
        elif self.open_time >= self.close_time:
            raise ValueError("La hora de apertura debe ser anterior a la de cierre.")
        return self


class BusinessHourReplaceRequest(CamelModel):
    """PUT /business-hours body: replaces the entire weekly set for one
    location (see app.repositories.business_hours_repository.replace_week)."""

    location_id: int
    hours: list[BusinessHourItem]

    @model_validator(mode="after")
    def _unique_days(self) -> BusinessHourReplaceRequest:
        days = [h.day_of_week for h in self.hours]
        if len(days) != len(set(days)):
            raise ValueError("Cada dia de la semana solo puede aparecer una vez.")
        return self
