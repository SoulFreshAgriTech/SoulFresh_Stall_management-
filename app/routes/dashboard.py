
from datetime import date, datetime, time, timedelta
from decimal import Decimal

from fastapi import APIRouter, Depends
from sqlalchemy.orm import Session
from sqlalchemy import func

from app.database import get_db
from app.models.location import Location
from app.models.stall import Stall
from app.models.customer import Customer
from app.models.user import User
from app.models.booking import Booking
from app.models.payment import Payment
from app.security import require_roles


router = APIRouter(
    prefix="/dashboard",
    tags=["Dashboard"]
)


def money(value):
    return round(float(value or 0), 2)


# --------------------------------------------------
# 1. DASHBOARD SUMMARY
# --------------------------------------------------

@router.get("/summary")
def get_dashboard_summary(
        db: Session = Depends(get_db),
        current_user: User = Depends(
            require_roles("MAIN_ADMIN", "SUB_ADMIN")
        )
):
    today = date.today()

    total_locations = db.query(Location).count()

    active_locations = db.query(Location).filter(
        Location.is_active == True
    ).count()

    total_stalls = db.query(Stall).count()

    active_stalls = db.query(Stall).filter(
        Stall.is_active == True
    ).count()

    total_customers = db.query(Customer).count()

    active_customers = db.query(Customer).filter(
        Customer.is_active == True
    ).count()

    total_subadmins = db.query(User).filter(
        User.role == "SUB_ADMIN"
    ).count()

    active_subadmins = db.query(User).filter(
        User.role == "SUB_ADMIN",
        User.is_active == True
    ).count()

    today_bookings = db.query(Booking).filter(
        Booking.booking_date == today,
        Booking.booking_status == "CONFIRMED"
    ).count()

    total_booking_amount = db.query(
        func.coalesce(func.sum(Booking.total_charges), 0)
    ).filter(
        Booking.booking_status == "CONFIRMED"
    ).scalar()

    total_collection = db.query(
        func.coalesce(func.sum(Payment.amount), 0)
    ).scalar()

    today_collection = db.query(
        func.coalesce(func.sum(Payment.amount), 0)
    ).filter(
        func.date(Payment.payment_date) == today
    ).scalar()

    confirmed_booking_paid = db.query(
        func.coalesce(func.sum(Payment.amount), 0)
    ).join(
        Booking,
        Payment.booking_id == Booking.id
    ).filter(
        Booking.booking_status == "CONFIRMED"
    ).scalar()

    pending_amount = max(
        Decimal(str(total_booking_amount or 0))
        - Decimal(str(confirmed_booking_paid or 0)),
        Decimal("0")
    )

    return {
        "dashboard_date": today,
        "total_locations": total_locations,
        "active_locations": active_locations,
        "total_stalls": total_stalls,
        "active_stalls": active_stalls,
        "total_customers": total_customers,
        "active_customers": active_customers,
        "total_subadmins": total_subadmins,
        "active_subadmins": active_subadmins,
        "today_confirmed_bookings": today_bookings,
        "today_collection": money(today_collection),
        "total_collection": money(total_collection),
        "total_confirmed_booking_amount": money(
            total_booking_amount
        ),
        "total_paid_for_confirmed_bookings": money(
            confirmed_booking_paid
        ),
        "pending_payment_amount": money(pending_amount)
    }


# --------------------------------------------------
# 2. RECENT BOOKINGS
# --------------------------------------------------

@router.get("/recent-bookings")
def get_recent_bookings(
        limit: int = 10,
        db: Session = Depends(get_db),
        current_user: User = Depends(
            require_roles("MAIN_ADMIN", "SUB_ADMIN")
        )
):
    limit = max(1, min(limit, 50))

    results = db.query(
        Booking,
        Customer.name,
        Customer.mobile,
        Location.location_name,
        Stall.stall_number
    ).join(
        Customer,
        Booking.customer_id == Customer.id
    ).join(
        Location,
        Booking.location_id == Location.id
    ).join(
        Stall,
        Booking.stall_id == Stall.id
    ).order_by(
        Booking.created_at.desc(),
        Booking.id.desc()
    ).limit(limit).all()

    bookings = []

    for booking, customer_name, mobile, location_name, stall_number in results:
        bookings.append({
            "booking_id": booking.id,
            "customer_id": booking.customer_id,
            "customer_name": customer_name,
            "customer_mobile": mobile,
            "location_id": booking.location_id,
            "location_name": location_name,
            "stall_id": booking.stall_id,
            "stall_number": stall_number,
            "booking_date": booking.booking_date,
            "table_count": booking.table_count,
            "total_charges": money(booking.total_charges),
            "booking_status": booking.booking_status,
            "created_at": booking.created_at
        })

    return {
        "total_returned": len(bookings),
        "bookings": bookings
    }


# --------------------------------------------------
# 3. DAILY, WEEKLY AND MONTHLY REVENUE
# --------------------------------------------------

@router.get("/revenue")
def get_dashboard_revenue(
        db: Session = Depends(get_db),
        current_user: User = Depends(
            require_roles("MAIN_ADMIN", "SUB_ADMIN")
        )
):
    today = date.today()

    # Daily: Today + previous 6 days
    daily_start = today - timedelta(days=6)

    # Weekly: Current week + previous 7 weeks
    current_week_start = today - timedelta(days=today.weekday())
    weekly_start = current_week_start - timedelta(weeks=7)

    # Monthly: Current month + previous 11 months
    current_month_start = today.replace(day=1)

    month_number = current_month_start.month - 11
    year_number = current_month_start.year

    while month_number <= 0:
        month_number += 12
        year_number -= 1

    monthly_start = date(year_number, month_number, 1)

    earliest_start = min(
        daily_start,
        weekly_start,
        monthly_start
    )

    start_datetime = datetime.combine(
        earliest_start,
        time.min
    )

    end_datetime = datetime.combine(
        today + timedelta(days=1),
        time.min
    )

    payments = db.query(Payment).filter(
        Payment.payment_date >= start_datetime,
        Payment.payment_date < end_datetime
    ).all()

    daily_totals = {}
    weekly_totals = {}
    monthly_totals = {}

    for payment in payments:
        if payment.payment_date is None:
            continue

        payment_day = payment.payment_date.date()
        amount = Decimal(str(payment.amount or 0))

        # Daily bucket
        daily_key = payment_day.isoformat()
        daily_totals[daily_key] = (
                daily_totals.get(daily_key, Decimal("0")) + amount
        )

        # Weekly bucket (Monday start)
        week_start = payment_day - timedelta(
            days=payment_day.weekday()
        )
        weekly_key = week_start.isoformat()

        weekly_totals[weekly_key] = (
                weekly_totals.get(weekly_key, Decimal("0")) + amount
        )

        # Monthly bucket
        monthly_key = payment_day.strftime("%Y-%m")

        monthly_totals[monthly_key] = (
                monthly_totals.get(monthly_key, Decimal("0")) + amount
        )

    daily = []

    for i in range(7):
        day = daily_start + timedelta(days=i)
        key = day.isoformat()

        daily.append({
            "date": key,
            "collection": money(daily_totals.get(key, 0))
        })

    weekly = []

    for i in range(8):
        week = weekly_start + timedelta(weeks=i)
        key = week.isoformat()

        weekly.append({
            "week_start": key,
            "collection": money(weekly_totals.get(key, 0))
        })

    monthly = []

    for i in range(12):
        month_index = monthly_start.month - 1 + i

        year = monthly_start.year + month_index // 12
        month = month_index % 12 + 1

        key = f"{year}-{month:02d}"

        monthly.append({
            "month": key,
            "collection": money(monthly_totals.get(key, 0))
        })

    return {
        "daily": daily,
        "weekly": weekly,
        "monthly": monthly
    }


# --------------------------------------------------
# 4. LOCATION-WISE BOOKING AND COLLECTION SUMMARY
# --------------------------------------------------

@router.get("/location-summary")
def get_location_summary(
        db: Session = Depends(get_db),
        current_user: User = Depends(
            require_roles("MAIN_ADMIN", "SUB_ADMIN")
        )
):
    locations = db.query(Location).order_by(
        Location.location_name
    ).all()

    bookings = db.query(Booking).all()

    payments = db.query(Payment).all()

    booking_payment_totals = {}

    for payment in payments:
        booking_payment_totals[payment.booking_id] = (
                booking_payment_totals.get(
                    payment.booking_id,
                    Decimal("0")
                )
                + Decimal(str(payment.amount or 0))
        )

    location_data = []

    for location in locations:

        location_bookings = [
            booking for booking in bookings
            if booking.location_id == location.id
        ]

        confirmed_bookings = [
            booking for booking in location_bookings
            if booking.booking_status == "CONFIRMED"
        ]

        confirmed_booking_ids = {
            booking.id for booking in confirmed_bookings
        }

        booking_amount = sum(
            (
                Decimal(str(booking.total_charges or 0))
                for booking in confirmed_bookings
            ),
            Decimal("0")
        )

        total_paid = sum(
            (
                amount
                for booking_id, amount in booking_payment_totals.items()
                if booking_id in confirmed_booking_ids
            ),
            Decimal("0")
        )

        location_collection = sum(
            (
                amount
                for booking_id, amount in booking_payment_totals.items()
                if any(
                booking.id == booking_id
                for booking in location_bookings
            )
            ),
            Decimal("0")
        )

        pending = max(
            booking_amount - total_paid,
            Decimal("0")
        )

        location_data.append({
            "location_id": location.id,
            "location_name": location.location_name,
            "city": location.city,
            "is_active": location.is_active,
            "is_booking_open": location.is_booking_open,
            "total_bookings": len(location_bookings),
            "confirmed_bookings": len(confirmed_bookings),
            "cancelled_bookings": (
                    len(location_bookings) - len(confirmed_bookings)
            ),
            "confirmed_booking_amount": money(booking_amount),
            "total_collection": money(location_collection),
            "paid_for_confirmed_bookings": money(total_paid),
            "pending_payment_amount": money(pending)
        })

    return {
        "total_locations": len(location_data),
        "locations": location_data
    }
