import re

from pydantic import (
    BaseModel,
    ConfigDict,
    Field,
    model_validator,
)


class CustomerCreate(BaseModel):
    name: str = Field(min_length=2, max_length=100)
    mobile: str = Field(min_length=10, max_length=15)

    alternate_mobile: str | None = None

    # Required fields
    address: str = Field(min_length=3, max_length=255)
    product_type: str = Field(min_length=2, max_length=100)

    # Identity proof fields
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

    @model_validator(mode="after")
    def validate_identity_proof(self):

        if not self.aadhaar_last4 and not self.pan_number:
            raise ValueError(
                "Please provide Aadhaar details or PAN number"
            )

        if self.aadhaar_last4:
            if not self.aadhaar_last4.isdigit():
                raise ValueError(
                    "Aadhaar last 4 digits must contain numbers only"
                )

        if self.pan_number:
            pan = self.pan_number.strip().upper()

            if not re.fullmatch(
                    r"[A-Z]{5}[0-9]{4}[A-Z]",
                    pan
            ):
                raise ValueError("Invalid PAN number format")

            self.pan_number = pan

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


class CustomerResponse(BaseModel):
    id: int
    name: str
    mobile: str
    alternate_mobile: str | None
    address: str
    product_type: str
    aadhaar_last4: str | None
    pan_number: str | None
    business_name: str | None
    partner_name: str | None
    partner_mobile: str | None
    is_active: bool

    model_config = ConfigDict(from_attributes=True)


class CustomerStatusUpdate(BaseModel):
    is_active: bool