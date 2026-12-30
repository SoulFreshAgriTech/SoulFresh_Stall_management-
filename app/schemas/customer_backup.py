
import re

from pydantic import (
    BaseModel,
    ConfigDict,
    Field,
    field_validator,
    model_validator,
)


class CustomerCreate(BaseModel):
    name: str = Field(min_length=2, max_length=100)
    mobile: str = Field(min_length=10, max_length=15)

    alternate_mobile: str | None = None

    address: str = Field(min_length=3, max_length=255)
    product_type: str = Field(min_length=2, max_length=100)

    # Store only last 4 digits, not the full Aadhaar number
    aadhaar_last4: str | None = Field(
        default=None,
        min_length=4,
        max_length=4
    )

    pan_number: str | None = Field(
        default=None,
        min_length=10,
        max_length=10
    )

    business_name: str | None = None
    partner_name: str | None = None
    partner_mobile: str | None = None

    @field_validator(
        "name",
        "mobile",
        "address",
        "product_type",
        mode="before"
    )
    @classmethod
    def clean_required_fields(cls, value):
        if isinstance(value, str):
            value = value.strip()

        if value is None or value == "":
            raise ValueError("This field is required")

        return value

    @field_validator(
        "alternate_mobile",
        "aadhaar_last4",
        "pan_number",
        "business_name",
        "partner_name",
        "partner_mobile",
        mode="before"
    )
    @classmethod
    def clean_optional_fields(cls, value):
        if isinstance(value, str):
            value = value.strip()
            return value or None
        return value

    @field_validator("aadhaar_last4")
    @classmethod
    def validate_aadhaar_last4(cls, value):
        if value is not None and not re.fullmatch(r"[0-9]{4}", value):
            raise ValueError(
                "Aadhaar last 4 digits must contain exactly 4 numbers"
            )
        return value

    @field_validator("pan_number")
    @classmethod
    def validate_pan(cls, value):
        if value is not None:
            value = value.upper()

            if not re.fullmatch(r"[A-Z]{5}[0-9]{4}[A-Z]", value):
                raise ValueError("Invalid PAN number format")

        return value

    @model_validator(mode="after")
    def validate_identity_proof(self):
        if not self.aadhaar_last4 and not self.pan_number:
            raise ValueError(
                "Enter Aadhaar last 4 digits or PAN number"
            )

        return self


class CustomerUpdate(BaseModel):
    name: str | None = None
    mobile: str | None = None
    alternate_mobile: str | None = None
    address: str | None = None
    product_type: str | None = None

    aadhaar_last4: str | None = None
    pan_number: str | None = None

    business_name: str | None = None
    partner_name: str | None = None
    partner_mobile: str | None = None

    @field_validator("pan_number", mode="before")
    @classmethod
    def clean_pan(cls, value):
        if isinstance(value, str):
            value = value.strip().upper()
            return value or None
        return value

    @field_validator("aadhaar_last4", mode="before")
    @classmethod
    def clean_aadhaar(cls, value):
        if isinstance(value, str):
            value = value.strip()
            return value or None
        return value

    @field_validator("aadhaar_last4")
    @classmethod
    def validate_aadhaar(cls, value):
        if value is not None and not re.fullmatch(r"[0-9]{4}", value):
            raise ValueError("Enter exactly 4 Aadhaar digits")
        return value

    @field_validator("pan_number")
    @classmethod
    def validate_pan_update(cls, value):
        if value is not None and not re.fullmatch(
                r"[A-Z]{5}[0-9]{4}[A-Z]", value
        ):
            raise ValueError("Invalid PAN number format")
        return value


class CustomerStatusUpdate(BaseModel):
    is_active: bool


class CustomerResponse(BaseModel):
    id: int
    name: str
    mobile: str
    alternate_mobile: str | None = None
    address: str
    product_type: str

    aadhaar_last4: str | None = None
    pan_number: str | None = None

    business_name: str | None = None
    partner_name: str | None = None
    partner_mobile: str | None = None

    is_active: bool

    model_config = ConfigDict(from_attributes=True)
