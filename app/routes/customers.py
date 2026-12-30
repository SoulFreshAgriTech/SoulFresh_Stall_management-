
from fastapi import (
    APIRouter,
    Depends,
    HTTPException,
    UploadFile,
    File,
    Response
)
from sqlalchemy.orm import Session
from sqlalchemy.exc import IntegrityError

from app.database import get_db
from app.models import Customer, User
from app.schemas.customer import (
    CustomerCreate,
    CustomerUpdate,
    CustomerStatusUpdate,
    CustomerResponse
)
from app.security import require_roles

router = APIRouter(prefix="/customers", tags=["Customers"])

allowed_users = require_roles("MAIN_ADMIN", "SUB_ADMIN")

MAX_PHOTO_SIZE = 5 * 1024 * 1024

IMAGE_TYPES = {
    "image/jpeg": b"\xff\xd8\xff",
    "image/png": b"\x89PNG\r\n\x1a\n"
}


def detect_image_type(content):
    if content.startswith(b"\xff\xd8\xff"):
        return "image/jpeg"

    if content.startswith(b"\x89PNG\r\n\x1a\n"):
        return "image/png"

    return None


# 1. Create customer
@router.post("/", response_model=CustomerResponse, status_code=201)
def create_customer(
        data: CustomerCreate,
        db: Session = Depends(get_db),
        current_user: User = Depends(allowed_users)
):
    mobile = data.mobile.strip()

    existing = db.query(Customer).filter(
        Customer.mobile == mobile
    ).first()

    if existing:
        raise HTTPException(409, "Customer mobile number already exists")

    customer = Customer(
        name=data.name.strip(),

        mobile=mobile,

        alternate_mobile=(
            data.alternate_mobile.strip()
            if data.alternate_mobile else None
        ),

        # Required fields
        address=data.address.strip(),

        product_type=data.product_type.strip(),

        # Identity Proof
        aadhaar_last4=(
            data.aadhaar_last4.strip()
            if data.aadhaar_last4 else None
        ),

        pan_number=(
            data.pan_number.strip().upper()
            if data.pan_number else None
        ),

        # Optional fields
        business_name=(
            data.business_name.strip()
            if data.business_name else None
        ),

        partner_name=(
            data.partner_name.strip()
            if data.partner_name else None
        ),

        partner_mobile=(
            data.partner_mobile.strip()
            if data.partner_mobile else None
        ),

        is_active=True
    )

    try:
        db.add(customer)
        db.commit()
        db.refresh(customer)
        return customer

    except IntegrityError:
        db.rollback()
        raise HTTPException(409, "Customer mobile number already exists")


# 2. Get all customers
@router.get("/", response_model=list[CustomerResponse])
def get_customers(
        include_inactive: bool = False,
        db: Session = Depends(get_db),
        current_user: User = Depends(allowed_users)
):
    query = db.query(Customer)

    if not include_inactive:
        query = query.filter(Customer.is_active.is_(True))

    return query.order_by(Customer.id.desc()).all()


# 3. Search customer by mobile
@router.get("/search", response_model=CustomerResponse)
def search_customer(
        mobile: str,
        db: Session = Depends(get_db),
        current_user: User = Depends(allowed_users)
):
    customer = db.query(Customer).filter(
        Customer.mobile == mobile.strip()
    ).first()

    if not customer:
        raise HTTPException(404, "Customer not found")

    return customer


# 4. Get customer by ID
@router.get("/{customer_id}", response_model=CustomerResponse)
def get_customer(
        customer_id: int,
        db: Session = Depends(get_db),
        current_user: User = Depends(allowed_users)
):
    customer = db.query(Customer).filter(
        Customer.id == customer_id
    ).first()

    if not customer:
        raise HTTPException(404, "Customer not found")

    return customer


# 5. Update customer
@router.patch("/{customer_id}", response_model=CustomerResponse)
def update_customer(
        customer_id: int,
        data: CustomerUpdate,
        db: Session = Depends(get_db),
        current_user: User = Depends(allowed_users)
):
    customer = db.query(Customer).filter(
        Customer.id == customer_id
    ).first()

    if not customer:
        raise HTTPException(404, "Customer not found")

    update_data = data.model_dump(exclude_unset=True)

    # Validate final customer identity details
    final_aadhaar = update_data.get(
        "aadhaar_last4",
        customer.aadhaar_last4
    )

    final_pan = update_data.get(
        "pan_number",
        customer.pan_number
    )

    if not final_aadhaar and not final_pan:
        raise HTTPException(
            status_code=422,
            detail="Customer must have Aadhaar last 4 digits or PAN number"
        )

    # Required fields cannot be cleared
    for required_field in ("name", "address", "product_type"):
        if required_field in update_data:
            value = update_data[required_field]

            if value is None or not str(value).strip():
                raise HTTPException(
                    status_code=422,
                    detail=f"{required_field} cannot be empty"
                )


    if "mobile" in update_data and update_data["mobile"] is not None:
        update_data["mobile"] = update_data["mobile"].strip()

        duplicate = db.query(Customer).filter(
            Customer.mobile == update_data["mobile"],
            Customer.id != customer_id
        ).first()

        if duplicate:
            raise HTTPException(
                409,
                "Mobile number already used by another customer"
            )

    for field, value in update_data.items():
        if isinstance(value, str):
            value = value.strip()

            if field == "pan_number" and value:
                value = value.upper()

        setattr(customer, field, value)

    try:
        db.commit()
        db.refresh(customer)
        return customer

    except IntegrityError:
        db.rollback()
        raise HTTPException(409, "Customer mobile number already exists")


# 6. Activate / deactivate customer
@router.patch("/{customer_id}/status", response_model=CustomerResponse)
def update_customer_status(
        customer_id: int,
        data: CustomerStatusUpdate,
        db: Session = Depends(get_db),
        current_user: User = Depends(allowed_users)
):
    customer = db.query(Customer).filter(
        Customer.id == customer_id
    ).first()

    if not customer:
        raise HTTPException(404, "Customer not found")

    customer.is_active = data.is_active
    db.commit()
    db.refresh(customer)

    return customer


# 7. Upload / Replace customer photo
@router.post("/{customer_id}/photo")
async def upload_customer_photo(
        customer_id: int,
        photo: UploadFile = File(...),
        db: Session = Depends(get_db),
        current_user: User = Depends(allowed_users)
):
    customer = db.query(Customer).filter(
        Customer.id == customer_id
    ).first()

    if not customer:
        raise HTTPException(404, "Customer not found")

    content = await photo.read(MAX_PHOTO_SIZE + 1)

    if not content:
        raise HTTPException(400, "Photo cannot be empty")

    if len(content) > MAX_PHOTO_SIZE:
        raise HTTPException(413, "Photo size must not exceed 5 MB")

    actual_type = detect_image_type(content)

    if actual_type is None:
        raise HTTPException(415, "Only JPG, JPEG and PNG images are allowed")

    if photo.content_type not in IMAGE_TYPES:
        raise HTTPException(415, "Invalid image content type")

    if photo.content_type != actual_type:
        raise HTTPException(415, "Image content does not match file type")

    customer.photo = content

    try:
        db.commit()
    except Exception:
        db.rollback()
        raise HTTPException(500, "Unable to save customer photo")
    finally:
        await photo.close()

    return {
        "message": "Customer photo uploaded successfully",
        "customer_id": customer_id,
        "file_type": actual_type,
        "size_bytes": len(content)
    }


# 8. View customer photo
@router.get("/{customer_id}/photo")
def get_customer_photo(
        customer_id: int,
        db: Session = Depends(get_db),
        current_user: User = Depends(allowed_users)
):
    customer = db.query(Customer).filter(
        Customer.id == customer_id
    ).first()

    if not customer:
        raise HTTPException(404, "Customer not found")

    if not customer.photo:
        raise HTTPException(404, "Customer photo not found")

    content_type = detect_image_type(customer.photo)

    if content_type is None:
        raise HTTPException(500, "Stored customer photo is invalid")

    return Response(
        content=customer.photo,
        media_type=content_type,
        headers={"Cache-Control": "private, no-store"}
    )


# 9. Delete customer photo
@router.delete("/{customer_id}/photo")
def delete_customer_photo(
        customer_id: int,
        db: Session = Depends(get_db),
        current_user: User = Depends(allowed_users)
):
    customer = db.query(Customer).filter(
        Customer.id == customer_id
    ).first()

    if not customer:
        raise HTTPException(404, "Customer not found")

    if not customer.photo:
        raise HTTPException(404, "Customer photo not found")

    customer.photo = None
    db.commit()

    return {
        "message": "Customer photo deleted successfully",
        "customer_id": customer_id
    }
