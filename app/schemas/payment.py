from datetime import datetime
from decimal import Decimal

from pydantic import BaseModel, Field, ConfigDict


class PaymentCreate(BaseModel):
    booking_id: int

    amount: Decimal = Field(
        gt=0,
        max_digits=10,
        decimal_places=2
    )

    payment_date: datetime | None = None

    payment_mode: str = Field(
        min_length=1,
        max_length=30
    )

    notes: str | None = Field(
        default=None,
        max_length=255
    )


class PaymentResponse(BaseModel):
    id: int
    booking_id: int
    amount: Decimal
    payment_date: datetime
    payment_mode: str
    received_by: int
    notes: str | None
    created_at: datetime

    model_config = ConfigDict(from_attributes=True)


class PaymentSummaryResponse(BaseModel):
    booking_id: int
    booking_total: Decimal
    total_paid: Decimal
    pending_amount: Decimal
    payment_status: str

    model_config = ConfigDict(from_attributes=True)