from datetime import date, datetime, time, timedelta
from decimal import Decimal

from fastapi import APIRouter, Depends, HTTPException, Query
from sqlalchemy import func
from sqlalchemy.orm import Session

from app.database import get_db
from app.security import require_roles

from app.models.booking import Booking
from app.models.payment import Payment
from app.models.customer import Customer
from app.models.location import Location
from app.models.stall import Stall


router = APIRouter(
    prefix="/reports",
    tags=["Reports"]
)


# COMMON DATE VALIDATION
def validate_dates(start_date, end_date):

    if start_date and end_date and start_date > end_date:
        raise HTTPException(
            status_code=400,
            detail="Start date cannot be greater than end date"
        )


# 1. BOOKING REPORT
@router.get("/bookings")
def booking_report(
        start_date: date | None = None,
        end_date: date | None = None,
        location_id: int | None = None,
        status: str | None = None,
        db: Session = Depends(get_db),
        current_user=Depends(
            require_roles("MAIN_ADMIN", "SUB_ADMIN")
        )
):

    validate_dates(start_date, end_date)

    query = (
        db.query(Booking, Customer, Location, Stall)
        .join(Customer, Booking.customer_id == Customer.id)
        .join(Location, Booking.location_id == Location.id)
        .join(Stall, Booking.stall_id == Stall.id)
    )

    if start_date:
        query = query.filter(
            Booking.booking_date >= start_date
        )

    if end_date:
        query = query.filter(
            Booking.booking_date <= end_date
        )

    if location_id:
        query = query.filter(
            Booking.location_id == location_id
        )

    if status:
        query = query.filter(
            Booking.booking_status == status.upper()
        )

    records = query.order_by(
        Booking.booking_date.desc(),
        Booking.id.desc()
    ).all()

    report_data = []

    total_bookings = len(records)
    total_confirmed = 0
    total_cancelled = 0
    total_booking_amount = Decimal("0.00")

    for booking, customer, location, stall in records:

        if booking.booking_status == "CONFIRMED":
            total_confirmed += 1
            total_booking_amount += booking.total_charges

        elif booking.booking_status == "CANCELLED":
            total_cancelled += 1

        report_data.append({
            "booking_id": booking.id,
            "booking_date": booking.booking_date,
            "customer_id": customer.id,
            "customer_name": customer.name,
            "customer_mobile": customer.mobile,
            "location_name": location.location_name,
            "stall_number": stall.stall_number,
            "table_count": booking.table_count,
            "stall_charge": booking.stall_charge,
            "per_table_charge": booking.per_table_charge,
            "total_charges": booking.total_charges,
            "booking_status": booking.booking_status
        })

    return {
        "total_bookings": total_bookings,
        "confirmed_bookings": total_confirmed,
        "cancelled_bookings": total_cancelled,
        "total_confirmed_booking_amount": total_booking_amount,
        "records": report_data
    }


# 2. PAYMENT COLLECTION REPORT
@router.get("/payments")
def payment_report(
        start_date: date | None = None,
        end_date: date | None = None,
        location_id: int | None = None,
        db: Session = Depends(get_db),
        current_user=Depends(
            require_roles("MAIN_ADMIN", "SUB_ADMIN")
        )
):

    validate_dates(start_date, end_date)

    query = (
        db.query(Payment, Booking, Customer, Location)
        .join(Booking, Payment.booking_id == Booking.id)
        .join(Customer, Booking.customer_id == Customer.id)
        .join(Location, Booking.location_id == Location.id)
    )

    if start_date:
        start_datetime = datetime.combine(
            start_date,
            time.min
        )

        query = query.filter(
            Payment.payment_date >= start_datetime
        )

    if end_date:
        end_datetime = datetime.combine(
            end_date + timedelta(days=1),
            time.min
        )

        query = query.filter(
            Payment.payment_date < end_datetime
        )

    if location_id:
        query = query.filter(
            Booking.location_id == location_id
        )

    records = query.order_by(
        Payment.payment_date.desc(),
        Payment.id.desc()
    ).all()

    report_data = []
    total_collection = Decimal("0.00")

    for payment, booking, customer, location in records:

        total_collection += payment.amount

        report_data.append({
            "payment_id": payment.id,
            "booking_id": booking.id,
            "customer_name": customer.name,
            "customer_mobile": customer.mobile,
            "location_name": location.location_name,
            "amount": payment.amount,
            "payment_date": payment.payment_date,
            "payment_mode": payment.payment_mode,
            "received_by": payment.received_by,
            "notes": payment.notes
        })

    return {
        "total_payment_records": len(records),
        "total_collection": total_collection,
        "records": report_data
    }


# 3. OUTSTANDING PAYMENT REPORT
@router.get("/outstanding")
def outstanding_report(
        start_date: date | None = None,
        end_date: date | None = None,
        location_id: int | None = None,
        db: Session = Depends(get_db),
        current_user=Depends(
            require_roles("MAIN_ADMIN", "SUB_ADMIN")
        )
):

    validate_dates(start_date, end_date)

    payment_totals = (
        db.query(
            Payment.booking_id.label("booking_id"),
            func.sum(Payment.amount).label("total_paid")
        )
        .group_by(Payment.booking_id)
        .subquery()
    )

    query = (
        db.query(
            Booking,
            Customer,
            Location,
            Stall,
            func.coalesce(
                payment_totals.c.total_paid,
                0
            ).label("total_paid")
        )
        .join(Customer, Booking.customer_id == Customer.id)
        .join(Location, Booking.location_id == Location.id)
        .join(Stall, Booking.stall_id == Stall.id)
        .outerjoin(
            payment_totals,
            Booking.id == payment_totals.c.booking_id
        )
        .filter(Booking.booking_status == "CONFIRMED")
    )

    if start_date:
        query = query.filter(
            Booking.booking_date >= start_date
        )

    if end_date:
        query = query.filter(
            Booking.booking_date <= end_date
        )

    if location_id:
        query = query.filter(
            Booking.location_id == location_id
        )

    records = query.order_by(
        Booking.booking_date.desc()
    ).all()

    report_data = []
    total_outstanding = Decimal("0.00")

    for booking, customer, location, stall, paid in records:

        total_paid = Decimal(str(paid))
        pending = booking.total_charges - total_paid

        if pending > 0:

            total_outstanding += pending

            report_data.append({
                "booking_id": booking.id,
                "booking_date": booking.booking_date,
                "customer_name": customer.name,
                "customer_mobile": customer.mobile,
                "location_name": location.location_name,
                "stall_number": stall.stall_number,
                "booking_total": booking.total_charges,
                "total_paid": total_paid,
                "pending_amount": pending
            })

    return {
        "total_outstanding_bookings": len(report_data),
        "total_outstanding_amount": total_outstanding,
        "records": report_data
    }


# 4. LOCATION-WISE REPORT
@router.get("/location-summary")
def location_report(
        start_date: date | None = None,
        end_date: date | None = None,
        db: Session = Depends(get_db),
        current_user=Depends(
            require_roles("MAIN_ADMIN", "SUB_ADMIN")
        )
):

    validate_dates(start_date, end_date)

    locations = db.query(Location).order_by(
        Location.location_name
    ).all()

    report_data = []

    for location in locations:

        booking_query = db.query(Booking).filter(
            Booking.location_id == location.id
        )

        if start_date:
            booking_query = booking_query.filter(
                Booking.booking_date >= start_date
            )

        if end_date:
            booking_query = booking_query.filter(
                Booking.booking_date <= end_date
            )

        bookings = booking_query.all()

        confirmed = [
            booking for booking in bookings
            if booking.booking_status == "CONFIRMED"
        ]

        cancelled = [
            booking for booking in bookings
            if booking.booking_status == "CANCELLED"
        ]

        booking_amount = sum(
            (booking.total_charges for booking in confirmed),
            Decimal("0.00")
        )

        # Payments received for bookings at this location
        payment_query = (
            db.query(Payment)
            .join(Booking, Payment.booking_id == Booking.id)
            .filter(Booking.location_id == location.id)
        )

        if start_date:
            payment_query = payment_query.filter(
                Booking.booking_date >= start_date
            )

        if end_date:
            payment_query = payment_query.filter(
                Booking.booking_date <= end_date
            )

        payments = payment_query.all()

        total_collection = sum(
            (payment.amount for payment in payments),
            Decimal("0.00")
        )

        confirmed_booking_ids = {
            booking.id for booking in confirmed
        }

        confirmed_collection = sum(
            (
                payment.amount for payment in payments
                if payment.booking_id in confirmed_booking_ids
            ),
            Decimal("0.00")
        )

        pending_amount = max(
            booking_amount - confirmed_collection,
            Decimal("0.00")
        )

        report_data.append({
            "location_id": location.id,
            "location_name": location.location_name,
            "city": location.city,
            "total_bookings": len(bookings),
            "confirmed_bookings": len(confirmed),
            "cancelled_bookings": len(cancelled),
            "confirmed_booking_amount": booking_amount,
            "total_collection": total_collection,
            "confirmed_booking_collection": confirmed_collection,
            "pending_amount": pending_amount
        })

    return {
        "total_locations": len(report_data),
        "locations": report_data
    }