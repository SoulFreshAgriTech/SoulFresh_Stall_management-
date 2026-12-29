from sqlalchemy import Column, Integer, String, Boolean, text, Date, JSON
from app.database import Base


class Location(Base):
    __tablename__ = "locations"

    id = Column(Integer, primary_key=True, index=True)

    location_name = Column(String(150), nullable=False)
    address = Column(String(255), nullable=False)
    city = Column(String(100), nullable=False)

    # New market management fields
    market_type = Column(String(20), nullable=True)
    opening_days = Column(JSON, nullable=True)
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