from __future__ import annotations

from datetime import date, datetime, time, timedelta

import pytest
from fastapi import FastAPI
from fastapi.testclient import TestClient
from pydantic import ValidationError

from app.errors import BadRequestError, clean_error_message
from app.mappers.availability_mapper import map_availability_block
from app.mappers.booking_mapper import map_booking_detail
from app.mappers.service_mapper import map_service
from app.mappers.tenant_mapper import map_tenant
from app.schemas.auth import RegisterOwnerRequest
from app.schemas.booking import BookingCustomerContact
from app.services.availability_service import AvailabilityService


def _owner(**over):
    base = dict(
        businessName="N",
        businessTypeId=1,
        slug="mi-negocio",
        businessEmail="a@b.com",
        ownerFirstName="A",
        ownerLastName="B",
        ownerEmail="o@b.com",
        password="12345678",
    )
    base.update(over)
    return base


@pytest.mark.parametrize(
    "over",
    [
        {"slug": "Bad Slug!"},
        {"slug": "ab"},
        {"ownerEmail": "notanemail"},
        {"businessEmail": "x"},
        {"password": "1234567"},
    ],
)
def test_register_owner_rejects_invalid(over) -> None:
    with pytest.raises(ValidationError):
        RegisterOwnerRequest(**_owner(**over))


def test_register_owner_accepts_valid() -> None:
    RegisterOwnerRequest(**_owner())


@pytest.mark.parametrize("over", [{"email": "bad"}, {"phone": "1"}, {"phone": "abc-defg"}])
def test_customer_contact_rejects_invalid(over) -> None:
    data = dict(firstName="A", lastName="B", email="a@b.com", phone="+506 8888-8888")
    data.update(over)
    with pytest.raises(ValidationError):
        BookingCustomerContact(**data)


def test_validation_error_shape() -> None:
    from app.deps import get_db
    from app.main import create_app

    app: FastAPI = create_app()
    app.dependency_overrides[get_db] = lambda: None
    client = TestClient(app, raise_server_exceptions=False)
    r = client.post("/api/v1/auth/register-owner", json=_owner(ownerEmail="bad", password="1"))
    assert r.status_code == 422
    body = r.json()
    assert body["detail"].startswith("Revisa los datos:")
    assert {"field": "ownerEmail"}.items() <= {
        k: v for e in body["errors"] for k, v in e.items()
    }.items() or any(
        e["field"].endswith("ownerEmail") or e["field"].endswith("owner_email")
        for e in body["errors"]
    )


def test_clean_error_message_both_dialects() -> None:
    odbc = "[42000] [Microsoft][ODBC Driver 18 for SQL Server][SQL Server]El bloque esta ocupado. (50040) (SQLExecDirectW)"
    assert clean_error_message(odbc) == "El bloque esta ocupado."
    ora = "ORA-20040: El bloque esta ocupado.\nORA-06512: at line 3"
    assert clean_error_message(ora) == "El bloque esta ocupado."


class _FakeRepo:
    def create_block(self, **kw):
        return 1


def test_create_block_in_past_rejected() -> None:
    svc = AvailabilityService(_FakeRepo())  # type: ignore[arg-type]
    past = date.today() - timedelta(days=2)
    with pytest.raises(BadRequestError, match="pasado"):
        svc.create_block(
            tenant_id=1, location_id=1, block_date=past, start_time=time(9), end_time=time(10)
        )
    future = date.today() + timedelta(days=2)
    assert (
        svc.create_block(
            tenant_id=1, location_id=1, block_date=future, start_time=time(9), end_time=time(10)
        )
        == 1
    )


def test_mappers_new_fields() -> None:
    assert (
        map_service(
            {
                "servicio_id": 1,
                "nombre": "a",
                "duracion_minutos": 30,
                "precio": None,
                "mostrar_precio": 0,
                "categoria_id": 4,
                "categoria_nombre": "Cat",
            }
        )["category_name"]
        == "Cat"
    )
    blk = map_availability_block(
        {
            "bloque_disponibilidad_id": 1,
            "fecha_bloque": date(2030, 1, 1),
            "hora_inicio": time(9),
            "hora_fin": time(10),
            "localidad_id": 3,
            "localidad_nombre": "Sede",
        }
    )
    assert blk["location_id"] == 3 and blk["location_name"] == "Sede"
    det = map_booking_detail(
        {
            "reservacion_id": 1,
            "nombre_cliente": "x",
            "nombre_servicio": "s",
            "fecha_reservacion": datetime(2030, 1, 1),
            "hora_inicio": time(9),
            "estado": "pending",
            "codigo_rastreo": "T",
            "nota_cliente": "n",
            "dominio_slug": "demo",
            "servicio_id": 5,
            "localidad_id": 2,
        }
    )
    assert (det["tenant_slug"], det["service_id"], det["location_id"], det["notes"]) == (
        "demo",
        5,
        2,
        "n",
    )
    assert (
        map_tenant(
            {"dominio_id": 1, "slug": "s", "nombre": "n", "correo": "a@b.com", "telefono": "123"}
        )["email"]
        == "a@b.com"
    )


def test_resolve_last_names_explicit_second_surname_wins():
    from app.services.booking_service import _resolve_last_names as b
    from app.services.customer_service import _resolve_last_names as c

    for fn in (b, c):
        assert fn("De la O", "Mora") == ("De la O", "Mora")
        assert fn("De la O", "") == ("De la O", None)
        assert fn("Perez Mora", None) == ("Perez", "Mora")
        assert fn("Perez", None) == ("Perez", None)


def test_map_customer_exposes_last_name_2():
    from app.mappers.customer_mapper import map_customer

    row = {
        "cliente_id": 1,
        "nombre": "A",
        "apellido_1": "B",
        "apellido_2": "C",
        "correo": "a@b.com",
        "telefono": "8888-8888",
        "notas": "n",
    }
    out = map_customer(row)
    assert out["last_name"] == "B C" and out["last_name_2"] == "C" and out["notes"] == "n"
