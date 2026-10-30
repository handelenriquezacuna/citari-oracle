"""DomainError hierarchy + SQL error-number range mapping.

50001-50019 -> 400, 50020-50039 -> 404, 50040-50059 -> 409, else -> 500.
"""

from __future__ import annotations

import pytest

from app.errors import (
    BadRequestError,
    ConflictError,
    InternalError,
    NotFoundError,
    domain_error_from_pyodbc_message,
    error_class_for_sql_number,
    extract_sql_error_number,
)


@pytest.mark.parametrize(
    ("number", "expected_cls"),
    [
        (50001, BadRequestError),
        (50005, BadRequestError),
        (50019, BadRequestError),
        (50020, NotFoundError),
        (50025, NotFoundError),
        (50039, NotFoundError),
        (50040, ConflictError),
        (50045, ConflictError),
        (50059, ConflictError),
        (50060, InternalError),
        (49999, InternalError),
        (99999, InternalError),
    ],
)
def test_error_class_for_sql_number(number: int, expected_cls: type) -> None:
    assert error_class_for_sql_number(number) is expected_cls


def test_bad_request_status_code() -> None:
    assert BadRequestError("bad").status == 400


def test_not_found_status_code() -> None:
    assert NotFoundError("missing").status == 404


def test_conflict_status_code() -> None:
    assert ConflictError("conflict").status == 409


def test_internal_status_code() -> None:
    assert InternalError("boom").status == 500


def test_extract_sql_error_number_from_driver_message() -> None:
    message = (
        "[42000] [Microsoft][ODBC Driver 18 for SQL Server][SQL Server]"
        "Servicio no encontrado (50025) (SQLExecDirectW)"
    )
    assert extract_sql_error_number(message) == 50025


def test_extract_sql_error_number_returns_none_when_absent() -> None:
    message = "[42000] [Microsoft][ODBC Driver 18 for SQL Server][SQL Server]Generic failure"
    assert extract_sql_error_number(message) is None


def test_domain_error_from_pyodbc_message_maps_to_400() -> None:
    message = "Datos invalidos (50005) (SQLExecDirectW)"
    exc = domain_error_from_pyodbc_message(message)
    assert isinstance(exc, BadRequestError)
    assert exc.status == 400
    assert exc.sql_error_number == 50005


def test_domain_error_from_pyodbc_message_maps_to_404() -> None:
    message = "Reservacion no encontrada (50025) (SQLExecDirectW)"
    exc = domain_error_from_pyodbc_message(message)
    assert isinstance(exc, NotFoundError)
    assert exc.status == 404
    assert exc.sql_error_number == 50025


def test_domain_error_from_pyodbc_message_maps_to_409() -> None:
    message = "Bloque ya reservado (50045) (SQLExecDirectW)"
    exc = domain_error_from_pyodbc_message(message)
    assert isinstance(exc, ConflictError)
    assert exc.status == 409
    assert exc.sql_error_number == 50045


def test_domain_error_from_pyodbc_message_unmapped_defaults_to_500() -> None:
    message = "Deadlock victim (1205) (SQLExecDirectW)"
    exc = domain_error_from_pyodbc_message(message)
    assert isinstance(exc, InternalError)
    assert exc.status == 500
    assert exc.sql_error_number is None


# --- Oracle format -------------------------------------------------------

from app.errors import (  # noqa: E402
    clean_oracle_message,
    domain_error_from_oracle,
    domain_number_to_oracle_code,
    oracle_code_to_domain_number,
)


@pytest.mark.parametrize(
    ("ora_code", "domain_number", "expected_cls", "status"),
    [
        (20001, 50001, BadRequestError, 400),
        (20019, 50019, BadRequestError, 400),
        (20024, 50024, NotFoundError, 404),
        (20039, 50039, NotFoundError, 404),
        (20040, 50040, ConflictError, 409),
        (20043, 50043, ConflictError, 409),
        (20059, 50059, ConflictError, 409),
    ],
)
def test_oracle_app_error_maps_to_domain_error(
    ora_code, domain_number, expected_cls, status
) -> None:
    exc = domain_error_from_oracle(ora_code, f"ORA-{ora_code}: algo fallo")
    assert isinstance(exc, expected_cls)
    assert exc.status == status
    assert exc.sql_error_number == domain_number
    assert oracle_code_to_domain_number(ora_code) == domain_number
    assert domain_number_to_oracle_code(domain_number) == ora_code


def test_oracle_negative_code_is_accepted() -> None:
    assert oracle_code_to_domain_number(-20024) == 50024


def test_oracle_code_outside_app_range_has_no_domain_number() -> None:
    assert oracle_code_to_domain_number(20100) is None
    assert oracle_code_to_domain_number(20000) is None


def test_oracle_detail_strips_ora_prefix_and_stack_lines() -> None:
    message = (
        "ORA-20024: Servicio no encontrado\n"
        'ORA-06512: at "CITARI.SP_CREAR_RESERVACION", line 30\n'
        "ORA-06512: at line 1"
    )
    exc = domain_error_from_oracle(20024, message)
    assert exc.detail == "Servicio no encontrado"
    assert clean_oracle_message(message) == "Servicio no encontrado"


def test_oracle_unique_violation_is_409() -> None:
    exc = domain_error_from_oracle(1, "ORA-00001: unique constraint (CITARI.UX) violated")
    assert isinstance(exc, ConflictError)
    assert exc.status == 409


def test_oracle_missing_parent_is_400() -> None:
    exc = domain_error_from_oracle(
        2291, "ORA-02291: integrity constraint violated - parent key not found"
    )
    assert isinstance(exc, BadRequestError)
    assert exc.status == 400


def test_oracle_other_error_is_500() -> None:
    exc = domain_error_from_oracle(942, "ORA-00942: table or view does not exist")
    assert isinstance(exc, InternalError)
