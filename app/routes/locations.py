
from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy.orm import Session

from app.database import get_db
from app.models import Location, User
from app.schemas.location import (
    LocationCreate,
    LocationUpdate,
    LocationResponse,
    LocationStatusUpdate,
    BookingStatusUpdate
)
from app.security import require_roles

router = APIRouter(
    prefix="/locations",
    tags=["Locations"]
)


# 1. CREATE LOCATION - MAIN ADMIN ONLY
@router.post("/", response_model=LocationResponse, status_code=201)
def create_location(
        location_data: LocationCreate,
        db: Session = Depends(get_db),
        current_user: User = Depends(require_roles("MAIN_ADMIN"))
):
    new_location = Location(
        location_name=location_data.location_name.strip(),
        address=location_data.address.strip(),
        city=location_data.city.strip(),

        market_type=location_data.market_type,
        opening_days=location_data.opening_days,
        planned_opening_date=location_data.planned_opening_date,
        actual_opening_date=location_data.actual_opening_date,

        is_active=True,
        is_booking_open=True
    )

    try:
        db.add(new_location)
        db.commit()
        db.refresh(new_location)
        return new_location
    except Exception:
        db.rollback()
        raise


# 2. GET ALL LOCATIONS - BOTH ROLES
@router.get("/", response_model=list[LocationResponse])
def get_locations(
        db: Session = Depends(get_db),
        current_user: User = Depends(
            require_roles("MAIN_ADMIN", "SUB_ADMIN")
        )
):
    return db.query(Location).order_by(
        Location.id.desc()
    ).all()


# 3. GET SINGLE LOCATION - BOTH ROLES
@router.get("/{location_id}", response_model=LocationResponse)
def get_location(
        location_id: int,
        db: Session = Depends(get_db),
        current_user: User = Depends(
            require_roles("MAIN_ADMIN", "SUB_ADMIN")
        )
):
    location = db.query(Location).filter(
        Location.id == location_id
    ).first()

    if not location:
        raise HTTPException(404, "Location not found")

    return location


# 4. UPDATE LOCATION - MAIN ADMIN ONLY
@router.put("/{location_id}", response_model=LocationResponse)
def update_location(
        location_id: int,
        location_data: LocationUpdate,
        db: Session = Depends(get_db),
        current_user: User = Depends(require_roles("MAIN_ADMIN"))
):
    location = db.query(Location).filter(
        Location.id == location_id
    ).first()

    if not location:
        raise HTTPException(404, "Location not found")
    update_data = location_data.model_dump(exclude_unset=True)

# Remove extra spaces from text fields
    update_data["location_name"] = update_data["location_name"].strip()
    update_data["address"] = update_data["address"].strip()
    update_data["city"] = update_data["city"].strip()

# Update only fields provided in the request
    for field, value in update_data.items():
          setattr(location, field, value)

    try:
        db.commit()
        db.refresh(location)
        return location
    except Exception:
        db.rollback()
        raise


# 5. ACTIVATE / DEACTIVATE LOCATION - MAIN ADMIN ONLY
@router.patch("/{location_id}/status", response_model=LocationResponse)
def update_location_status(
        location_id: int,
        status_data: LocationStatusUpdate,
        db: Session = Depends(get_db),
        current_user: User = Depends(require_roles("MAIN_ADMIN"))
):
    location = db.query(Location).filter(
        Location.id == location_id
    ).first()

    if not location:
        raise HTTPException(404, "Location not found")

    location.is_active = status_data.is_active

    # Inactive location cannot accept new bookings.
    if not status_data.is_active:
        location.is_booking_open = False

    try:
        db.commit()
        db.refresh(location)
        return location
    except Exception:
        db.rollback()
        raise


# 6. OPEN / CLOSE BOOKINGS - MAIN ADMIN ONLY
@router.patch(
    "/{location_id}/booking-status",
    response_model=LocationResponse
)
def update_booking_status(
        location_id: int,
        status_data: BookingStatusUpdate,
        db: Session = Depends(get_db),
        current_user: User = Depends(require_roles("MAIN_ADMIN"))
):
    location = db.query(Location).filter(
        Location.id == location_id
    ).first()

    if not location:
        raise HTTPException(404, "Location not found")

    if status_data.is_booking_open and not location.is_active:
        raise HTTPException(
            status_code=400,
            detail="Inactive location cannot accept bookings"
        )

    location.is_booking_open = status_data.is_booking_open

    try:
        db.commit()
        db.refresh(location)
        return location
    except Exception:
        db.rollback()
        raise
