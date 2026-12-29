
from sqlalchemy import (
    Column,
    Integer,
    String,
    Date,
    DateTime,
    ForeignKey,
    Numeric,
    Computed,
    Index,
    CheckConstraint
)
from sqlalchemy.sql import func

from app.database import Base


class Booking(Base):

    __tablename__ = "bookings"

    id = Column(Integer, primary_key=True, index=True)

    customer_id = Column(
        Integer,
        ForeignKey("customers.id"),
        nullable=False
    )

    location_id = Column(
        Integer,
        ForeignKey("locations.id"),
        nullable=False
    )

    stall_id = Column(
        Integer,
        ForeignKey("stalls.id"),
        nullable=False
    )

    booking_date = Column(Date, nullable=False)

    table_count = Column(Integer, nullable=False)

    stall_charge = Column(Numeric(10, 2), nullable=False)

    per_table_charge = Column(Numeric(10, 2), nullable=False)

    total_charges = Column(Numeric(10, 2), nullable=False)

    booking_status = Column(
        String(20),
        nullable=False,
        default="CONFIRMED"
    )

    created_by = Column(
        Integer,
        ForeignKey("users.id"),
        nullable=False
    )

    updated_by = Column(
        Integer,
        ForeignKey("users.id")
    )

    created_at = Column(
        DateTime,
        server_default=func.now()
    )

    updated_at = Column(
        DateTime,
        onupdate=func.now()
    )

    # Duplicate booking protection

    active_stall_id = Column(
        Integer,
        Computed(
            "CASE WHEN booking_status = 'CONFIRMED' "
            "THEN stall_id ELSE NULL END",
            persisted=True
        )
    )

    active_customer_id = Column(
        Integer,
        Computed(
            "CASE WHEN booking_status = 'CONFIRMED' "
            "THEN customer_id ELSE NULL END",
            persisted=True
        )
    )

    __table_args__ = (

        Index(
            "uq_active_stall_per_day",
            "active_stall_id",
            "booking_date",
            unique=True
        ),

        Index(
            "uq_active_customer_per_day",
            "active_customer_id",
            "booking_date",
            unique=True
        ),

        CheckConstraint(
            "table_count > 0",
            name="check_booking_table_count"
        ),

        CheckConstraint(
            "stall_charge >= 0 AND "
            "per_table_charge >= 0 AND "
            "total_charges >= 0",
            name="check_booking_charges"
        ),
    )
