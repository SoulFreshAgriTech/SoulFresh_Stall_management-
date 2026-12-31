
from datetime import date
from typing import Literal, Optional

from pydantic import BaseModel, ConfigDict, Field

LayoutType = Literal["ROW", "CURVE", "LOOP"]


class LocationCreate(BaseModel):
    model_config = ConfigDict(str_strip_whitespace=True)

    main_location_id: int = Field(gt=0)
    area_id: int = Field(gt=0)

    location_name: str = Field(min_length=2, max_length=150)
    address: str = Field(min_length=2, max_length=255)
    city: str = Field(min_length=2, max_length=100)

    market_type: Optional[str] = None
    opening_days: Optional[list[str]] = None
    layout_type: Optional[LayoutType] = None

    planned_opening_date: Optional[date] = None
    actual_opening_date: Optional[date] = None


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

    planned_opening_date: Optional[date] = None
    actual_opening_date: Optional[date] = None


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

    planned_opening_date: Optional[date] = None
    actual_opening_date: Optional[date] = None

    is_active: bool
    is_booking_open: bool

    model_config = ConfigDict(from_attributes=True)


class LocationAreaUpdate(BaseModel):
    area_id: int = Field(gt=0)
