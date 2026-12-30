from sqlalchemy import (
    Column,
    Integer,
    String,
    DateTime,
    LargeBinary,
    Boolean,
)
from sqlalchemy.sql import func

from app.database import Base


class Customer(Base):
    __tablename__ = "customers"

    id = Column(Integer, primary_key=True, index=True)

    name = Column(String(100), nullable=False)
    mobile = Column(
        String(15),
        nullable=False,
        unique=True,
        index=True
    )

    alternate_mobile = Column(String(15), nullable=True)

    # Required customer details
    address = Column(String(255), nullable=False)
    product_type = Column(String(100), nullable=False)

    # Identity proof
    aadhaar_last4 = Column(String(4), nullable=True)
    pan_number = Column(String(10), nullable=True)

    photo = Column(LargeBinary, nullable=True)

    business_name = Column(String(150), nullable=True)

    partner_name = Column(String(100), nullable=True)
    partner_mobile = Column(String(15), nullable=True)

    is_active = Column(
        Boolean,
        default=True,
        nullable=False,
        server_default="1"
    )

    created_at = Column(
        DateTime,
        server_default=func.now()
    )