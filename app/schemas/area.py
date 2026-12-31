
from pydantic import BaseModel, ConfigDict, Field, field_validator
from typing import Optional


class AreaCreate(BaseModel):
    model_config = ConfigDict(str_strip_whitespace=True)

    main_location_id: int = Field(gt=0)

    area_name: str = Field(min_length=2, max_length=150)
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


class AreaUpdate(BaseModel):
    model_config = ConfigDict(str_strip_whitespace=True)

    main_location_id: Optional[int] = Field(
        default=None,
        gt=0
    )

    area_name: Optional[str] = Field(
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

    @field_validator("area_name", "city", "state")
    @classmethod
    def reject_null(cls, value):
        # Leaving a field out is fine; sending null is not.
        if value is None:
            raise ValueError("This field cannot be null")
        return value


class AreaStatusUpdate(BaseModel):
    is_active: bool


class AreaResponse(BaseModel):
    id: int
    main_location_id: Optional[int] = None

    area_name: str
    city: str
    state: str

    description: Optional[str] = None
    is_active: bool

    model_config = ConfigDict(from_attributes=True)
