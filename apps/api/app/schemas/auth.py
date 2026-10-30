"""Wire contracts for /auth/* (WP7a).

No dedicated frontend type file exists yet for the `user` shape
(apps/frontend/types/ has no auth.ts) - field names mirror the established
firstName/lastName convention (see apps/frontend/types/customer.ts) plus the
JWT's own role/tenantId claims (app.security.TokenPayload).
"""

from __future__ import annotations

from typing import Annotated, Literal

from pydantic import EmailStr, Field

from app.schemas.common import CamelModel


class LoginRequest(CamelModel):
    email: str
    password: str
    # Optional hint for which table to look the email up in first; see
    # app.services.auth_service.AuthService.authenticate for the exact
    # resolution order when omitted.
    role: Literal["owner", "superadmin"] | None = None


class UserResponse(CamelModel):
    id: int
    first_name: str
    last_name: str
    email: str
    role: Literal["owner", "superadmin"]
    # Present only for role == "owner" (never set for superadmin).
    tenant_id: int | None = None


class TokenResponse(CamelModel):
    access_token: str
    token_type: str = "bearer"
    user: UserResponse


class RegisterOwnerRequest(CamelModel):
    business_name: str
    business_type_id: int
    slug: Annotated[str, Field(min_length=3, max_length=60, pattern=r"^[a-z0-9]+(-[a-z0-9]+)*$")]
    business_email: EmailStr
    owner_first_name: str
    owner_last_name: str
    owner_email: EmailStr
    password: Annotated[str, Field(min_length=8)]
    phone: str | None = None


class RegisterOwnerResponse(CamelModel):
    tenant_id: int
    owner: UserResponse
    message: str


class MeResponse(UserResponse):
    """GET /auth/me returns exactly the same shape as TokenResponse.user."""
