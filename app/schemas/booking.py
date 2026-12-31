
from datetime import date
from decimal import Decimal

from pydantic import BaseModel, Field, ConfigDict


class BookingCreate(BaseModel):

    customer_id: int
    location_id: int
    stall_id: int

    booking_date: date

    table_count: int = Field(gt=0)

    stall_charge: Decimal = Field(ge=0)
    per_table_charge: Decimal = Field(ge=0)


class BookingUpdate(BaseModel):

    customer_id: int | None = None
    location_id: int | None = None
    stall_id: int | None = None

    booking_date: date | None = None

    table_count: int | None = Field(default=None, gt=0)

    stall_charge: Decimal | None = Field(default=None, ge=0)
    per_table_charge: Decimal | None = Field(default=None, ge=0)


class BookingResponse(BaseModel):

    id: int
    customer_id: int
    location_id: int
    stall_id: int

    booking_date: date
    table_count: int

    stall_charge: Decimal
    per_table_charge: Decimal
    total_charges: Decimal

    booking_status: str
    created_by: int | None = None

    model_config = ConfigDict(from_attributes=True)
