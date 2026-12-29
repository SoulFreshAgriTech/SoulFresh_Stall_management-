
from pydantic import BaseModel, ConfigDict, Field
from datetime import datetime


class SubAdminRegistrationCreate(BaseModel):
    name: str = Field(min_length=2, max_length=100)
    username: str = Field(min_length=4, max_length=50)
    password: str = Field(min_length=8, max_length=128)


class RegistrationReview(BaseModel):
    rejection_reason: str | None = Field(default=None, max_length=255)


class RegistrationRequestResponse(BaseModel):
    id: int
    name: str
    username: str
    status: str
    reviewed_by: int | None
    reviewed_at: datetime | None
    rejection_reason: str | None
    created_at: datetime | None

    model_config = ConfigDict(from_attributes=True)


class SubAdminResponse(BaseModel):
    id: int
    name: str
    username: str
    role: str
    is_active: bool
    created_at: datetime | None

    model_config = ConfigDict(from_attributes=True)


class SubAdminStatusUpdate(BaseModel):
    is_active: bool
