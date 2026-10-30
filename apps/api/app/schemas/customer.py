"""Matches apps/frontend/types/customer.ts."""

from __future__ import annotations

from typing import Annotated

from pydantic import EmailStr, Field

from app.schemas.booking import PHONE_PATTERN
from app.schemas.common import CamelModel

Phone = Annotated[str, Field(pattern=PHONE_PATTERN)]


class CustomerResponse(CamelModel):
    customer_id: int
    first_name: str
    last_name: str
    last_name_2: str | None = None
    email: str
    phone: str
    notes: str | None = None


class CustomerCreateRequest(CamelModel):
    first_name: str
    last_name: str
    last_name_2: str | None = None
    email: EmailStr
    phone: Phone
    notes: str | None = None


class CustomerUpdateRequest(CamelModel):
    first_name: str | None = None
    last_name: str | None = None
    last_name_2: str | None = None
    email: EmailStr | None = None
    phone: Phone | None = None
    notes: str | None = None
