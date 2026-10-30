"""Shared FastAPI dependencies: DB connection-per-request and JWT auth guards.

CurrentOwner / CurrentSuperadmin / CurrentUser are Annotated dependency
aliases (the "Annotated[..., Depends(...)]" pattern) that routers use as
parameter type hints, e.g.:

    @router.get("/bookings")
    def list_bookings(owner: CurrentOwner) -> ...:
        ...

CurrentOwner and CurrentSuperadmin additionally enforce the matching role;
CurrentUser (WP7a, used by GET /auth/me) accepts either role. INVARIANT:
the tenant/dominio_id a router acts on always comes from CurrentOwner's
`tenantId` JWT claim - it is never read from the request path/body/query.
"""

from __future__ import annotations

from collections.abc import Generator
from typing import Annotated

from fastapi import Depends, Header, HTTPException, Request

from app.config import Settings, get_settings
from app.db import ConnectionFactory, get_connection
from app.db import DbConnection as _RawConnection
from app.security import TokenError, TokenPayload, decode_access_token


def get_db(request: Request) -> Generator[_RawConnection, None, None]:
    """Yields a DB connection (pyodbc or oracledb) scoped to the current request, taken from
    the ConnectionFactory stored on app.state at startup (see main.py)."""
    factory: ConnectionFactory = request.app.state.db_factory
    yield from get_connection(factory)


DbConnection = Annotated[_RawConnection, Depends(get_db)]


def _decode_bearer_token(authorization: str | None, settings: Settings) -> TokenPayload:
    if not authorization or not authorization.lower().startswith("bearer "):
        raise HTTPException(status_code=401, detail="missing bearer token")
    token = authorization.split(" ", 1)[1].strip()
    try:
        return decode_access_token(
            token, secret=settings.jwt_secret, algorithm=settings.jwt_algorithm
        )
    except TokenError as exc:
        raise HTTPException(status_code=401, detail=str(exc)) from exc


def get_current_owner(
    *,
    authorization: Annotated[str | None, Header()] = None,
    settings: Annotated[Settings, Depends(get_settings)],
) -> TokenPayload:
    payload = _decode_bearer_token(authorization, settings)
    if payload.role != "owner":
        raise HTTPException(status_code=403, detail="owner role required")
    if payload.tenant_id is None:
        # Defense in depth: create_access_token always stamps tenantId for
        # role "owner", so this only fires for a hand-crafted/malformed
        # token - never trust a request-supplied tenant id as a fallback.
        raise HTTPException(status_code=401, detail="token missing tenantId claim")
    return payload


def get_current_active_owner(
    owner: Annotated[TokenPayload, Depends(get_current_owner)],
    db: DbConnection,
) -> TokenPayload:
    """Owner guard for panel endpoints: re-checks (fn_dominio_activo) on every
    request that the owner's tenant is still active, so a token issued before
    a suspension stops working. Not used by /auth/me nor logout."""
    from app.repositories.tenant_repository import TenantRepository

    status = TenantRepository(db).get_status(owner.tenant_id)
    if status is None or not status.get("esta_activo"):
        raise HTTPException(
            status_code=403,
            detail="Tu negocio está suspendido. Contacta al administrador.",
        )
    return owner


def get_current_superadmin(
    *,
    authorization: Annotated[str | None, Header()] = None,
    settings: Annotated[Settings, Depends(get_settings)],
) -> TokenPayload:
    payload = _decode_bearer_token(authorization, settings)
    if payload.role != "superadmin":
        raise HTTPException(status_code=403, detail="superadmin role required")
    return payload


def get_current_user(
    *,
    authorization: Annotated[str | None, Header()] = None,
    settings: Annotated[Settings, Depends(get_settings)],
) -> TokenPayload:
    """Accepts either role - used by GET /auth/me, which reports on whoever
    the token belongs to instead of requiring a specific role."""
    return _decode_bearer_token(authorization, settings)


CurrentOwner = Annotated[TokenPayload, Depends(get_current_active_owner)]
CurrentSuperadmin = Annotated[TokenPayload, Depends(get_current_superadmin)]
CurrentUser = Annotated[TokenPayload, Depends(get_current_user)]
