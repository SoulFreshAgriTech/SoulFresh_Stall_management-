
from sqlalchemy import Column, Integer, String, DateTime, ForeignKey
from sqlalchemy.sql import func

from app.database import Base


class SubAdminRegistrationRequest(Base):
    __tablename__ = "subadmin_registration_requests"

    id = Column(Integer, primary_key=True, index=True)

    name = Column(String(100), nullable=False)
    username = Column(String(50), nullable=False, unique=True)
    password_hash = Column(String(255), nullable=False)

    status = Column(String(20), nullable=False, default="PENDING")

    reviewed_by = Column(Integer, ForeignKey("users.id"), nullable=True)
    reviewed_at = Column(DateTime, nullable=True)
    rejection_reason = Column(String(255), nullable=True)

    created_at = Column(DateTime, server_default=func.now())
