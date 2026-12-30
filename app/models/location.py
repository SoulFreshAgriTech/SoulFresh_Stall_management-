from sqlalchemy import (
    Column,
    Integer,
    String,
    Boolean,
    text,
    Date,
    JSON,
    ForeignKey
)

from app.database import Base


class Location(Base):
    __tablename__ = "locations"

    id = Column(Integer, primary_key=True, index=True)

    # Main Area reference
    area_id = Column(
        Integer,
        ForeignKey("areas.id"),
        nullable=True,
        index=True
    )

    # Market details
    location_name = Column(String(150), nullable=False)
    address = Column(String(255), nullable=False)
    city = Column(String(100), nullable=False)

    market_type = Column(String(20), nullable=True)
    opening_days = Column(JSON, nullable=True)

    # ROW, CURVE or LOOP. Empty means ROW.
    layout_type = Column(String(20), nullable=True)

    planned_opening_date = Column(Date, nullable=True)
    actual_opening_date = Column(Date, nullable=True)

    is_active = Column(
        Boolean,
        default=True,
        server_default=text("1"),
        nullable=False
    )

    is_booking_open = Column(
        Boolean,
        default=True,
        server_default=text("1"),
        nullable=False
    )