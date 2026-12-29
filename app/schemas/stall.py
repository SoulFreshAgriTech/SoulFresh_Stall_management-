
from pydantic import BaseModel, ConfigDict, Field


class StallCreate(BaseModel):
    location_id: int
    stall_number: str = Field(min_length=1, max_length=30)
    stall_size: str | None = None
    category: str | None = None
    total_table_count: int = Field(ge=1)


class StallUpdate(BaseModel):
    stall_number: str = Field(min_length=1, max_length=30)
    stall_size: str | None = None
    category: str | None = None
    total_table_count: int = Field(ge=1)


class StallStatusUpdate(BaseModel):
    is_active: bool


class StallResponse(BaseModel):
    id: int
    location_id: int
    stall_number: str
    stall_size: str | None
    category: str | None
    total_table_count: int
    is_active: bool

    model_config = ConfigDict(from_attributes=True)
