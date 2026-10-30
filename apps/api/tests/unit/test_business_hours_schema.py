import pytest
from pydantic import ValidationError

from app.schemas.hours import BusinessHourItem, BusinessHourReplaceRequest


def _item(**kw):
    return {"dayOfWeek": 1, "openTime": "09:00", "closeTime": "17:00", "isClosed": False, **kw}


def test_valid_day():
    h = BusinessHourItem.model_validate(_item())
    assert h.open_time.hour == 9


@pytest.mark.parametrize(
    "bad",
    [
        _item(dayOfWeek=7),
        _item(dayOfWeek=-1),
        _item(openTime="18:00", closeTime="08:00"),
        _item(openTime="09:00", closeTime="09:00"),
        _item(openTime=None),
    ],
)
def test_invalid_day(bad):
    with pytest.raises(ValidationError):
        BusinessHourItem.model_validate(bad)


def test_closed_day_drops_times():
    h = BusinessHourItem.model_validate(_item(isClosed=True))
    assert h.open_time is None and h.close_time is None


def test_duplicate_days_rejected():
    with pytest.raises(ValidationError):
        BusinessHourReplaceRequest.model_validate(
            {"locationId": 1, "hours": [_item(), _item()]}
        )
