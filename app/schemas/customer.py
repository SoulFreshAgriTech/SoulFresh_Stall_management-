
from pydantic import BaseModel, ConfigDict, Field


class CustomerCreate(BaseModel):
    name: str = Field(min_length=2, max_length=100)
    mobile: str = Field(min_length=10, max_length=15)
    alternate_mobile: str | None = None
    address: str | None = None
    pan_number: str | None = Field(default=None, max_length=10)
    business_name: str | None = None
    product_type: str | None = None
    partner_name: str | None = None
    partner_mobile: str | None = None
    partnership_structure: str | None = None


class CustomerUpdate(BaseModel):
    name: str | None = Field(default=None, min_length=2, max_length=100)
    mobile: str | None = Field(default=None, min_length=10, max_length=15)
    alternate_mobile: str | None = None
    address: str | None = None
    pan_number: str | None = Field(default=None, max_length=10)
    business_name: str | None = None
    product_type: str | None = None
    partner_name: str | None = None
    partner_mobile: str | None = None
    partnership_structure: str | None = None


class CustomerStatusUpdate(BaseModel):
    is_active: bool


class CustomerResponse(BaseModel):
    id: int
    name: str
    mobile: str
    alternate_mobile: str | None
    address: str | None
    pan_number: str | None
    business_name: str | None
    product_type: str | None
    partner_name: str | None
    partner_mobile: str | None
    partnership_structure: str | None
    is_active: bool
    created_at: object | None

    model_config = ConfigDict(from_attributes=True)
