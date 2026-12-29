
from sqlalchemy import Column, Integer, String, DateTime, ForeignKey, Numeric
from sqlalchemy.sql import func
from app.database import Base


class Payment(Base):
    __tablename__ = "payments"

    id = Column(Integer, primary_key=True, index=True)

    booking_id = Column(Integer, ForeignKey("bookings.id"), nullable=False)

    amount = Column(Numeric(10, 2), nullable=False)
    payment_date = Column(DateTime, server_default=func.now())
    payment_mode = Column(String(30), nullable=False)

    received_by = Column(Integer, ForeignKey("users.id"), nullable=False)

    notes = Column(String(255))
    created_at = Column(DateTime, server_default=func.now())
