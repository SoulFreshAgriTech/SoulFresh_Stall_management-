
from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy.orm import Session
from sqlalchemy import func
from sqlalchemy.exc import IntegrityError
from decimal import Decimal

from app.database import get_db
from app.models import Booking, Customer, Location, Stall, User
from app.models.booking_history import BookingHistory
from app.schemas.booking import BookingCreate, BookingResponse
from app.security import require_roles
from app.models.payment import Payment
from app.schemas.booking import (
    BookingCreate,
    BookingUpdate,
    BookingResponse
)

router = APIRouter(
    prefix="/bookings",
    tags=["Bookings"]
)


# 1. CREATE BOOKING
@router.post("/", response_model=BookingResponse, status_code=201)
def create_booking(
        booking_data: BookingCreate,
        db: Session = Depends(get_db),
        current_user: User = Depends(
            require_roles("MAIN_ADMIN", "SUB_ADMIN")
        )
):

    # Check customer
    customer = db.query(Customer).filter(
        Customer.id == booking_data.customer_id
    ).first()

    if not customer:
        raise HTTPException(404, "Customer not found")

    # Check location
    location = db.query(Location).filter(
        Location.id == booking_data.location_id,
        Location.is_active == True
    ).first()

    if not location:
        raise HTTPException(404, "Location not found or inactive")

    if not location.is_booking_open:
        raise HTTPException(
            400,
            "Bookings are currently closed for this location"
        )

    # Check stall
    stall = db.query(Stall).filter(
        Stall.id == booking_data.stall_id,
        Stall.location_id == booking_data.location_id,
        Stall.is_active == True
    ).first()

    if not stall:
        raise HTTPException(
            404,
            "Stall not found in selected location"
        )

    # Check table capacity
    if booking_data.table_count > stall.total_table_count:
        raise HTTPException(
            400,
            f"Only {stall.total_table_count} tables available"
        )

    # Calculate total charges
    total = (
            booking_data.stall_charge
            + booking_data.table_count * booking_data.per_table_charge
    )

    new_booking = Booking(
        customer_id=booking_data.customer_id,
        location_id=booking_data.location_id,
        stall_id=booking_data.stall_id,
        booking_date=booking_data.booking_date,
        table_count=booking_data.table_count,
        stall_charge=booking_data.stall_charge,
        per_table_charge=booking_data.per_table_charge,
        total_charges=total,
        booking_status="CONFIRMED",

        # JWT मधून logged-in user ID
        created_by=current_user.id,
        updated_by=current_user.id
    )

    try:
        db.add(new_booking)
        db.flush()

        # Booking creation history
        history = BookingHistory(
            booking_id=new_booking.id,
            action="CREATED",
            changed_by=current_user.id,
            old_values=None,
            new_values={
                "customer_id": new_booking.customer_id,
                "location_id": new_booking.location_id,
                "stall_id": new_booking.stall_id,
                "booking_date": new_booking.booking_date.isoformat(),
                "table_count": new_booking.table_count,
                "total_charges": str(new_booking.total_charges),
                "booking_status": new_booking.booking_status
            }
        )

        db.add(history)
        db.commit()
        db.refresh(new_booking)

    except IntegrityError:
        db.rollback()
        raise HTTPException(
            status_code=409,
            detail=(
                "This customer or stall already has a confirmed "
                "booking on this date"
            )
        )

    return new_booking


# 2. GET ALL BOOKINGS
@router.get("/", response_model=list[BookingResponse])
def get_all_bookings(
        db: Session = Depends(get_db),
        current_user: User = Depends(
            require_roles("MAIN_ADMIN", "SUB_ADMIN")
        )
):

    return db.query(Booking).order_by(
        Booking.booking_date.desc()
    ).all()


# 3. GET BOOKING BY ID
@router.get("/{booking_id}", response_model=BookingResponse)
def get_booking(
        booking_id: int,
        db: Session = Depends(get_db),
        current_user: User = Depends(
            require_roles("MAIN_ADMIN", "SUB_ADMIN")
        )
):

    booking = db.query(Booking).filter(
        Booking.id == booking_id
    ).first()

    if not booking:
        raise HTTPException(404, "Booking not found")

    return booking


# 4. CANCEL BOOKING
@router.patch("/{booking_id}/cancel", response_model=BookingResponse)
def cancel_booking(
        booking_id: int,
        db: Session = Depends(get_db),
        current_user: User = Depends(
            require_roles("MAIN_ADMIN", "SUB_ADMIN")
        )
):

    booking = db.query(Booking).filter(
        Booking.id == booking_id
    ).first()

    if not booking:
        raise HTTPException(404, "Booking not found")

    # Sub-admin can cancel only own booking
    if (
            current_user.role == "SUB_ADMIN"
            and booking.created_by != current_user.id
    ):
        raise HTTPException(
            403,
            "You can cancel only bookings created by you"
        )

    if booking.booking_status != "CONFIRMED":
        raise HTTPException(
            400,
            "Only confirmed bookings can be cancelled"
        )

    old_values = {
        "booking_status": booking.booking_status,
        "customer_id": booking.customer_id,
        "stall_id": booking.stall_id,
        "booking_date": booking.booking_date.isoformat(),
        "total_charges": str(booking.total_charges)
    }

    booking.booking_status = "CANCELLED"
    booking.updated_by = current_user.id

    history = BookingHistory(
        booking_id=booking.id,
        action="CANCELLED",
        changed_by=current_user.id,
        old_values=old_values,
        new_values={
            "booking_status": "CANCELLED"
        }
    )

    db.add(history)
    db.commit()
    db.refresh(booking)

    return booking


@router.put("/{booking_id}", response_model=BookingResponse)
def update_booking(
        booking_id: int,
        booking_data: BookingUpdate,
        db: Session = Depends(get_db),
        current_user: User = Depends(
            require_roles("MAIN_ADMIN", "SUB_ADMIN")
        )
):
    booking = db.query(Booking).filter(
        Booking.id == booking_id
    ).first()

    if not booking:
        raise HTTPException(404, "Booking not found")

    if (
            current_user.role == "SUB_ADMIN"
            and booking.created_by != current_user.id
    ):
        raise HTTPException(
            403,
            "You can update only bookings created by you"
        )

    if booking.booking_status != "CONFIRMED":
        raise HTTPException(
            400,
            "Only confirmed bookings can be updated"
        )

    updates = booking_data.model_dump(exclude_unset=True)

    if not updates:
        raise HTTPException(400, "No update data provided")

    if any(value is None for value in updates.values()):
        raise HTTPException(400, "Update fields cannot be null")

    old_values = {
        "customer_id": booking.customer_id,
        "location_id": booking.location_id,
        "stall_id": booking.stall_id,
        "booking_date": booking.booking_date.isoformat(),
        "table_count": booking.table_count,
        "stall_charge": str(booking.stall_charge),
        "per_table_charge": str(booking.per_table_charge),
        "total_charges": str(booking.total_charges)
    }

    customer_id = updates.get("customer_id", booking.customer_id)
    location_id = updates.get("location_id", booking.location_id)
    stall_id = updates.get("stall_id", booking.stall_id)
    booking_date = updates.get("booking_date", booking.booking_date)
    table_count = updates.get("table_count", booking.table_count)
    stall_charge = updates.get("stall_charge", booking.stall_charge)
    per_table_charge = updates.get(
        "per_table_charge", booking.per_table_charge
    )

    customer = db.query(Customer).filter(
        Customer.id == customer_id
    ).first()

    if not customer:
        raise HTTPException(404, "Customer not found")

    location = db.query(Location).filter(
        Location.id == location_id,
        Location.is_active == True
    ).first()

    if not location:
        raise HTTPException(404, "Location not found or inactive")

    if not location.is_booking_open:
        raise HTTPException(400, "Bookings are closed for this location")

    stall = db.query(Stall).filter(
        Stall.id == stall_id,
        Stall.location_id == location_id,
        Stall.is_active == True
    ).first()

    if not stall:
        raise HTTPException(404, "Stall not found in selected location")

    if table_count > stall.total_table_count:
        raise HTTPException(
            400,
            f"Only {stall.total_table_count} tables available"
        )


    total = stall_charge + (table_count * per_table_charge)

    # Calculate total payments already received
    total_paid = db.query(
        func.coalesce(func.sum(Payment.amount), 0)
    ).filter(
        Payment.booking_id == booking.id
    ).scalar()

    total_paid = Decimal(str(total_paid))
    new_booking_total = Decimal(str(total))

    # Prevent reducing booking total below paid amount
    if new_booking_total < total_paid:
        raise HTTPException(
            status_code=400,
            detail=(
                f"Booking total cannot be less than "
                f"already paid amount. "
                f"Already paid: {total_paid}, "
                f"New booking total: {new_booking_total}"
            )
        )

    booking.customer_id = customer_id
    booking.location_id = location_id
    booking.stall_id = stall_id
    booking.booking_date = booking_date
    booking.table_count = table_count
    booking.stall_charge = stall_charge
    booking.per_table_charge = per_table_charge
    booking.total_charges = total
    booking.updated_by = current_user.id

    new_values = {
        "customer_id": customer_id,
        "location_id": location_id,
        "stall_id": stall_id,
        "booking_date": booking_date.isoformat(),
        "table_count": table_count,
        "stall_charge": str(stall_charge),
        "per_table_charge": str(per_table_charge),
        "total_charges": str(total)
    }

    history = BookingHistory(
        booking_id=booking.id,
        action="UPDATED",
        changed_by=current_user.id,
        old_values=old_values,
        new_values=new_values
    )

    try:
        db.add(history)
        db.commit()
        db.refresh(booking)

    except IntegrityError:
        db.rollback()
        raise HTTPException(
            409,
            "This customer or stall already has a confirmed booking on this date"
        )

    return booking


