from decimal import Decimal

from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy.orm import Session
from sqlalchemy import func
from sqlalchemy.exc import IntegrityError

from app.database import get_db
from app.models import User
from app.models.booking import Booking
from app.models.payment import Payment
from app.schemas.payment import (
    PaymentCreate,
    PaymentResponse,
    PaymentSummaryResponse
)
from app.security import require_roles
router = APIRouter(
    prefix="/payments",
    tags=["Payments"]
)


# 1. ADD PAYMENT
@router.post("/", response_model=PaymentResponse, status_code=201)
def create_payment(
        payment_data: PaymentCreate,
        db: Session = Depends(get_db),
        current_user: User = Depends(
            require_roles("MAIN_ADMIN", "SUB_ADMIN")
        )
):

    # Lock booking row to prevent simultaneous overpayments
    booking = db.query(Booking).filter(
        Booking.id == payment_data.booking_id
    ).with_for_update().first()

    if not booking:
        raise HTTPException(
            status_code=404,
            detail="Booking not found"
        )

    if booking.booking_status != "CONFIRMED":
        raise HTTPException(
            status_code=400,
            detail="Payment cannot be added to a cancelled booking"
        )

    # Calculate previous payments
    paid_amount = db.query(
        func.coalesce(func.sum(Payment.amount), 0)
    ).filter(
        Payment.booking_id == booking.id
    ).scalar()

    paid_amount = Decimal(str(paid_amount))

    pending_amount = booking.total_charges - paid_amount

    # Prevent overpayment
    if payment_data.amount > pending_amount:
        raise HTTPException(
            status_code=400,
            detail=f"Payment exceeds pending amount. Pending: {pending_amount}"
        )

    new_payment = Payment(
        booking_id=booking.id,
        amount=payment_data.amount,
        payment_mode=payment_data.payment_mode.strip().upper(),
        received_by=current_user.id,
        notes=payment_data.notes
    )

    if payment_data.payment_date is not None:
        new_payment.payment_date = payment_data.payment_date

    try:
        db.add(new_payment)
        db.commit()
        db.refresh(new_payment)

    except IntegrityError:
        db.rollback()
        raise HTTPException(
            status_code=400,
            detail="Unable to save payment"
        )

    return new_payment


# 2. GET ALL PAYMENTS
@router.get("/", response_model=list[PaymentResponse])
def get_all_payments(
        db: Session = Depends(get_db),
        current_user: User = Depends(
            require_roles("MAIN_ADMIN", "SUB_ADMIN")
        )
):

    return db.query(Payment).order_by(
        Payment.payment_date.desc()
    ).all()


# 3. GET PAYMENT BY ID
@router.get("/{payment_id}", response_model=PaymentResponse)
def get_payment(
        payment_id: int,
        db: Session = Depends(get_db),
        current_user: User = Depends(
            require_roles("MAIN_ADMIN", "SUB_ADMIN")
        )
):

    payment = db.query(Payment).filter(
        Payment.id == payment_id
    ).first()

    if not payment:
        raise HTTPException(
            status_code=404,
            detail="Payment not found"
        )

    return payment


# 4. GET PAYMENTS BY BOOKING
@router.get(
    "/booking/{booking_id}",
    response_model=list[PaymentResponse]
)
def get_booking_payments(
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
        raise HTTPException(
            status_code=404,
            detail="Booking not found"
        )

    payments = db.query(Payment).filter(
        Payment.booking_id == booking_id
    ).order_by(
        Payment.payment_date.desc()
    ).all()

    return payments

@router.get(
    "/booking/{booking_id}/summary",
    response_model=PaymentSummaryResponse
)
def get_payment_summary(
        booking_id: int,
        db: Session = Depends(get_db),
        current_user=Depends(
            require_roles("MAIN_ADMIN", "SUB_ADMIN")
        )
):
    # Check whether booking exists
    booking = db.query(Booking).filter(
        Booking.id == booking_id
    ).first()

    if not booking:
        raise HTTPException(
            status_code=404,
            detail="Booking not found"
        )

    # Calculate total payments received
    total_paid = db.query(
        func.coalesce(func.sum(Payment.amount), 0)
    ).filter(
        Payment.booking_id == booking_id
    ).scalar()

    total_paid = Decimal(str(total_paid))
    booking_total = Decimal(str(booking.total_charges))

    # Calculate pending amount
    pending_amount = max(
        booking_total - total_paid,
        Decimal("0.00")
    )

    # Determine payment status
    if total_paid <= 0:
        payment_status = "UNPAID"

    elif total_paid >= booking_total:
        payment_status = "PAID"

    else:
        payment_status = "PARTIALLY_PAID"

    return {
        "booking_id": booking_id,
        "booking_total": booking_total,
        "total_paid": total_paid,
        "pending_amount": pending_amount,
        "payment_status": payment_status
    }