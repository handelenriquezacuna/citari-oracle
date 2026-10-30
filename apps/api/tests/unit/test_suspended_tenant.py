"""Suspended tenant: panel guard (403) and public endpoints (404)."""

from __future__ import annotations

import pytest
from fastapi import HTTPException

from app import deps
from app.security import TokenPayload


class _Repo:
    status: dict | None = None

    def __init__(self, _db) -> None:
        pass

    def get_status(self, _tid):
        return _Repo.status


def _owner() -> TokenPayload:
    return TokenPayload(sub="1", role="owner", tenant_id=7)


def test_active_owner_guard_blocks_suspended(monkeypatch) -> None:
    monkeypatch.setattr("app.repositories.tenant_repository.TenantRepository", _Repo)
    _Repo.status = {"dominio_id": 7, "estado_nombre": "suspendido", "esta_activo": 0}
    with pytest.raises(HTTPException) as exc:
        deps.get_current_active_owner(_owner(), db=object())
    assert exc.value.status_code == 403
    assert exc.value.detail == "Tu negocio está suspendido. Contacta al administrador."


def test_active_owner_guard_allows_active(monkeypatch) -> None:
    monkeypatch.setattr("app.repositories.tenant_repository.TenantRepository", _Repo)
    _Repo.status = {"dominio_id": 7, "estado_nombre": "activo", "esta_activo": 1}
    owner = _owner()
    assert deps.get_current_active_owner(owner, db=object()) is owner


@pytest.mark.parametrize("fn", ["get_public_services", "get_public_availability"])
def test_public_endpoints_404_when_inactive(monkeypatch, fn) -> None:
    from app.errors import NotFoundError
    from app.routers import public

    monkeypatch.setattr(public.TenantService, "get_public_tenant", lambda self, slug: None)
    with pytest.raises(NotFoundError):
        getattr(public, fn)("x", object())
