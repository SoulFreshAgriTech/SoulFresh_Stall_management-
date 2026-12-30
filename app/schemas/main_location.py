
from typing import Optional

from pydantic import BaseModel, ConfigDict, Field, field_validator


class MainLocationCreate(BaseModel):
    model_config = ConfigDict(str_strip_whitespace=True)

    name: str = Field(min_length=2, max_length=150)
    city: str = Field(min_length=2, max_length=100)
    state: str = Field(
        default="Maharashtra",
        min_length=2,
        max_length=100
    )
    description: Optional[str] = Field(
        default=None,
        max_length=255
    )


class MainLocationUpdate(BaseModel):
    model_config = ConfigDict(str_strip_whitespace=True)

    name: Optional[str] = Field(
        default=None,
        min_length=2,
        max_length=150
    )
    city: Optional[str] = Field(
        default=None,
        min_length=2,
        max_length=100
    )
    state: Optional[str] = Field(
        default=None,
        min_length=2,
        max_length=100
    )
    description: Optional[str] = Field(
        default=None,
        max_length=255
    )

    @field_validator("name", "city", "state")
    @classmethod
    def reject_null(cls, value):
        # Leaving a field out is fine; sending null is not.
        if value is None:
            raise ValueError("This field cannot be null")
        return value


class MainLocationStatusUpdate(BaseModel):
    is_active: bool


class MainLocationResponse(BaseModel):
    id: int
    name: str
    city: str
    state: str
    description: Optional[str] = None
    is_active: bool

    model_config = ConfigDict(from_attributes=True)
