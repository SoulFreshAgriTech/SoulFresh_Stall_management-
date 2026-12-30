from sqlalchemy import Column, Integer, String, Boolean, text
from app.database import Base


class MainLocation(Base):
    __tablename__ = "main_locations"

    id = Column(Integer, primary_key=True, index=True)

    name = Column(
        String(150),
        nullable=False,
        unique=True
    )

    city = Column(
        String(100),
        nullable=False
    )

    state = Column(
        String(100),
        nullable=False,
        default="Maharashtra"
    )

    description = Column(
        String(255),
        nullable=True
    )

    is_active = Column(
        Boolean,
        default=True,
        server_default=text("1"),
        nullable=False
    )