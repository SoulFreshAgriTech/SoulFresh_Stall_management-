from pydantic import BaseModel, ConfigDict, Field


class Shape(BaseModel):
    model_config = ConfigDict(allow_inf_nan=False)


class LayoutStall(Shape):
    # Empty for a new stall
    id: int | None = None
    stall_number: str = Field(min_length=1, max_length=30)
    total_table_count: int = Field(default=1, ge=1, le=1000)

    pos_x: float
    pos_y: float
    width: float = Field(default=50, gt=0, le=10000)
    height: float = Field(default=40, gt=0, le=10000)
    rotation: float = 0


class LayoutItem(Shape):
    """A road, gate, block or label."""
    type: str = Field(min_length=1, max_length=30)
    label: str = Field(default="", max_length=200)

    x: float
    y: float
    w: float = Field(default=100, gt=0, le=10000)
    h: float = Field(default=40, gt=0, le=10000)
    rotation: float = 0

    points: list[tuple[float, float]] | None = Field(
        default=None, max_length=5000
    )


class LayoutSave(BaseModel):
    layout_width: int = Field(ge=1, le=20000)
    layout_height: int = Field(ge=1, le=20000)
    layout_items: list[LayoutItem] = Field(default=[], max_length=1000)
    stalls: list[LayoutStall] = Field(default=[], max_length=2000)
    removed_stall_ids: list[int] = Field(default=[], max_length=5000)
