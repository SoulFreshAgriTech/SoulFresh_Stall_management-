
from sqlalchemy import Column, Integer, String, DateTime, ForeignKey, JSON
from sqlalchemy.sql import func
from app.database import Base


class BookingHistory(Base):
    __tablename__ = "booking_history"

    id = Column(Integer, primary_key=True, index=True)

    booking_id = Column(Integer, ForeignKey("bookings.id"), nullable=False)

    action = Column(String(30), nullable=False)

    changed_by = Column(Integer, ForeignKey("users.id"), nullable=False)

    old_values = Column(JSON)
    new_values = Column(JSON)

    changed_at = Column(DateTime, server_default=func.now())
