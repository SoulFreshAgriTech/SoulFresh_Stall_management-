from sqlalchemy import (
    Column,
    Integer,
    String,
    Boolean,
    Float,
    ForeignKey,
    UniqueConstraint
)

from app.database import Base


class Stall(Base):
    __tablename__ = "stalls"

    __table_args__ = (
        UniqueConstraint(
            "location_id",
            "stall_number",
            name="uq_stalls_location_stall_number"
        ),
    )

    id = Column(Integer, primary_key=True, index=True)

    location_id = Column(
        Integer,
        ForeignKey("locations.id"),
        nullable=False
    )

    stall_number = Column(String(30), nullable=False)
    stall_size = Column(String(50))
    category = Column(String(100))

    total_table_count = Column(Integer, nullable=False, default=1)

    is_active = Column(Boolean, default=True)

    # Place on the bazaar map. Empty until the stall is placed.
    pos_x = Column(Float, nullable=True)
    pos_y = Column(Float, nullable=True)
    width = Column(Float, nullable=True)
    height = Column(Float, nullable=True)
    rotation = Column(Float, nullable=True)