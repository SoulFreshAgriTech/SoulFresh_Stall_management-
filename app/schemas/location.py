
from datetime import date
from typing import Literal, Optional

from pydantic import BaseModel, ConfigDict, Field, field_validator

LayoutType = Literal["ROW", "CURVE", "LOOP"]
CARETAKER_DAYS = {
    "MONDAY", "TUESDAY", "WEDNESDAY", "THURSDAY",
    "FRIDAY", "SATURDAY", "SUNDAY"
}


def check_caretakers(caretakers):
    """{"MONDAY": "Vinod"}: one caretaker for each day."""
    if caretakers is None:
        return None

    result = {
        day.strip().upper(): name.strip() for day, name in caretakers.items()
    }

    if set(result) - CARETAKER_DAYS:
        raise ValueError("Use day names from MONDAY to SUNDAY")

    if any(len(name) > 100 for name in result.values()):
        raise ValueError("A caretaker name can have at most 100 characters")

    return {day: name for day, name in result.items() if name}


class LocationCreate(BaseModel):
    model_config = ConfigDict(str_strip_whitespace=True)

    # Optional: taken from the Area if left out. If sent, it must match.
    main_location_id: Optional[int] = Field(default=None, gt=0)
    # The app sends no area_id. Then city is the place, "Shivajinagar, PMC".
    area_id: Optional[int] = Field(default=None, gt=0)

    location_name: str = Field(min_length=2, max_length=150)
    address: str = Field(min_length=2, max_length=255)
    city: str = Field(min_length=2, max_length=100)

    market_type: Optional[str] = None
    opening_days: Optional[list[str]] = None
    layout_type: Optional[LayoutType] = None
    caretakers: Optional[dict[str, str]] = None

    planned_opening_date: Optional[date] = None
    actual_opening_date: Optional[date] = None

    _caretakers = field_validator("caretakers")(check_caretakers)


class LocationUpdate(BaseModel):
    model_config = ConfigDict(str_strip_whitespace=True)

    main_location_id: Optional[int] = Field(default=None, gt=0)
    area_id: Optional[int] = Field(default=None, gt=0)

    location_name: str = Field(min_length=2, max_length=150)
    address: str = Field(min_length=2, max_length=255)
    city: str = Field(min_length=2, max_length=100)

    market_type: Optional[str] = None
    opening_days: Optional[list[str]] = None
    layout_type: Optional[LayoutType] = None
    caretakers: Optional[dict[str, str]] = None

    planned_opening_date: Optional[date] = None
    actual_opening_date: Optional[date] = None

    _caretakers = field_validator("caretakers")(check_caretakers)


class LocationStatusUpdate(BaseModel):
    is_active: bool


class BookingStatusUpdate(BaseModel):
    is_booking_open: bool


class LocationResponse(BaseModel):
    id: int
    area_id: Optional[int] = None

    location_name: str
    address: str
    city: str

    market_type: Optional[str] = None
    opening_days: Optional[list[str]] = None
    layout_type: Optional[LayoutType] = None
    caretakers: Optional[dict[str, str]] = None

    planned_opening_date: Optional[date] = None
    actual_opening_date: Optional[date] = None

    is_active: bool
    is_booking_open: bool

    model_config = ConfigDict(from_attributes=True)


class LocationAreaUpdate(BaseModel):
    area_id: int = Field(gt=0)
