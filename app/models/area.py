
from sqlalchemy import (
    Column,
    Integer,
    String,
    Boolean,
    ForeignKey,
    text
)

from app.database import Base


class Area(Base):
    __tablename__ = "areas"

    id = Column(Integer, primary_key=True, index=True)

    main_location_id = Column(
        Integer,
        ForeignKey("main_locations.id"),
        nullable=True,
        index=True
    )

    area_name = Column(String(150), nullable=False)
    city = Column(String(100), nullable=False)

    state = Column(
        String(100),
        nullable=False,
        default="Maharashtra"
    )

    description = Column(String(255), nullable=True)

    is_active = Column(
        Boolean,
        default=True,
        server_default=text("1"),
        nullable=False
    )
