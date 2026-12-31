"""The bazaar list and the stall map, as the app needs them."""
from datetime import date as date_type

from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.database import get_db
from app.models import Area, Booking, Customer, Location, MainLocation
from app.models import Stall, User
from app.routes.day_wise import stall_order
from app.routes.locations import WEEK_DAYS, market_runs_on_day
from app.schemas.layout import LayoutSave
from app.security import require_roles
from app.services.places import place_text


router = APIRouter(tags=["Bazaar Map"])


def days_for_app(market):
    return [
        day.upper() for day in WEEK_DAYS
        if market_runs_on_day(market.opening_days, day)
    ]


def confirmed_bookings(db, day, location_id=None):
    query = db.query(Booking, Customer).join(
        Customer, Booking.customer_id == Customer.id
    ).filter(
        Booking.booking_date == day,
        Booking.booking_status == "CONFIRMED"
    )

    if location_id is not None:
        query = query.filter(Booking.location_id == location_id)

    return {booking.stall_id: (booking, person) for booking, person in query}


# 1. ALL BAZAARS WITH FREE AND BOOKED STALLS ON ONE DATE
@router.get("/areas/bazaars")
def get_bazaars(
        date: date_type | None = None,
        db: Session = Depends(get_db),
        current_user: User = Depends(
            require_roles("MAIN_ADMIN", "SUB_ADMIN")
        )
):
    booked_ids = set(confirmed_bookings(db, date or date_type.today()))
    stalls = {}

    for stall_id, location_id, pos_x in db.query(
            Stall.id, Stall.location_id, Stall.pos_x
    ).filter(Stall.is_active == True):
        stalls.setdefault(location_id, []).append((stall_id, pos_x))

    rows = (
        db.query(Location, Area, MainLocation)
        .outerjoin(Area, Location.area_id == Area.id)
        .outerjoin(MainLocation, Area.main_location_id == MainLocation.id)
        .order_by(Location.location_name, Location.id)
        .all()
    )
    result = []

    for market, area, main_location in rows:
        own = stalls.get(market.id, [])
        booked = sum(stall_id in booked_ids for stall_id, _ in own)

        result.append({
            "id": market.id,
            "location_name": market.location_name,
            "address": market.address,
            "city": place_text(market, area, main_location),
            "area_id": market.area_id,
            "main_location_id": main_location.id if main_location else None,
            "market_type": market.market_type,
            "opening_days": days_for_app(market),
            "caretakers": market.caretakers or {},
            "planned_opening_date": market.planned_opening_date,
            "actual_opening_date": market.actual_opening_date,
            "is_active": market.is_active,
            "is_booking_open": market.is_booking_open,
            "total_stalls": len(own),
            "booked_stalls": booked,
            "free_stalls": len(own) - booked,
            "has_layout": bool(market.layout_items) or any(
                pos_x is not None for _, pos_x in own
            )
        })

    return result


def layout_answer(db, market, day):
    area = db.get(Area, market.area_id) if market.area_id else None
    main_location = (
        db.get(MainLocation, area.main_location_id)
        if area and area.main_location_id else None
    )
    bookings = confirmed_bookings(db, day, market.id) if day else {}
    stalls = db.query(Stall).filter(Stall.location_id == market.id).all()

    def booking_of(stall):
        if stall.id not in bookings:
            return None

        booking, person = bookings[stall.id]
        return {
            "id": booking.id,
            "customer_id": person.id,
            "customer_name": person.name,
            "customer_mobile": person.mobile,
            "table_count": booking.table_count,
            "total_charges": booking.total_charges
        }

    return {
        "location_id": market.id,
        "location_name": market.location_name,
        "city": place_text(market, area, main_location),
        "is_active": market.is_active,
        "is_booking_open": market.is_booking_open,
        "opening_days": days_for_app(market),
        "caretakers": market.caretakers or {},
        "layout_width": market.layout_width,
        "layout_height": market.layout_height,
        "layout_items": market.layout_items or [],
        "stalls": [
            {
                "id": stall.id,
                "stall_number": stall.stall_number,
                "stall_size": stall.stall_size,
                "category": stall.category,
                "total_table_count": stall.total_table_count,
                "is_active": bool(stall.is_active),
                "pos_x": stall.pos_x,
                "pos_y": stall.pos_y,
                "width": stall.width,
                "height": stall.height,
                "rotation": stall.rotation,
                "booking": booking_of(stall)
            }
            for stall in sorted(stalls, key=stall_order)
        ]
    }


# 2. STALL MAP OF ONE BAZAAR. WITH A DATE, ALSO ITS BOOKINGS
@router.get("/locations/{location_id}/layout")
def get_layout(
        location_id: int,
        date: date_type | None = None,
        db: Session = Depends(get_db),
        current_user: User = Depends(
            require_roles("MAIN_ADMIN", "SUB_ADMIN")
        )
):
    market = db.get(Location, location_id)

    if not market:
        raise HTTPException(404, "Market not found")

    return layout_answer(db, market, date)


def remove_stalls(db, stalls):
    """Stalls that were ever booked are only switched off, to keep history."""
    if not stalls:
        return

    names = {stall.id: stall.stall_number for stall in stalls}
    bookings = db.query(
        Booking.stall_id, Booking.booking_date, Booking.booking_status
    ).filter(Booking.stall_id.in_(names)).all()

    today = date_type.today()
    coming = {
        names[stall_id] for stall_id, day, status in bookings
        if status == "CONFIRMED" and day >= today
    }

    if coming:
        raise HTTPException(
            409,
            f"Stall {', '.join(sorted(coming))} has a booking for today or "
            "later. Cancel the booking first."
        )

    used = {stall_id for stall_id, _, _ in bookings}

    for stall in stalls:
        if stall.id in used:
            stall.is_active = False
            stall.pos_x = stall.pos_y = None
        else:
            db.delete(stall)


# 3. SAVE THE STALL MAP - MAIN ADMIN ONLY
@router.put("/locations/{location_id}/layout")
def save_layout(
        location_id: int,
        data: LayoutSave,
        db: Session = Depends(get_db),
        current_user: User = Depends(require_roles("MAIN_ADMIN"))
):
    # The lock lets two admins save only one after the other.
    market = db.query(Location).filter(
        Location.id == location_id
    ).with_for_update().first()

    if not market:
        raise HTTPException(404, "Market not found")

    existing = {
        stall.id: stall for stall in
        db.query(Stall).filter(Stall.location_id == location_id)
    }
    sent_ids = [stall.id for stall in data.stalls if stall.id is not None]
    numbers = [stall.stall_number.strip() for stall in data.stalls]

    if len(set(sent_ids)) != len(sent_ids) or set(sent_ids) - set(existing):
        raise HTTPException(
            409,
            "This structure was changed by someone else. Open it again."
        )

    if not all(numbers):
        raise HTTPException(400, "Every stall needs a number")

    if len({number.casefold() for number in numbers}) != len(numbers):
        raise HTTPException(400, "Two stalls have the same number")

    removed = [
        existing[stall_id] for stall_id in set(data.removed_stall_ids)
        if stall_id in existing and stall_id not in sent_ids
    ]
    remove_stalls(db, removed)

    # Two stalls may swap numbers, so changed numbers are cleared first.
    for item, number in zip(data.stalls, numbers):
        if item.id and existing[item.id].stall_number != number:
            existing[item.id].stall_number = f"~{item.id}"

    db.flush()

    # Stalls that still exist but are not on the map that was sent
    others = {
        stall.stall_number.casefold(): stall
        for stall in db.query(Stall).filter(
            Stall.location_id == location_id
        )
        if stall.id not in sent_ids
    }

    for item, number in zip(data.stalls, numbers):
        other = others.get(number.casefold())

        if other and (item.id or other.is_active):
            raise HTTPException(
                409,
                f"Stall number {number} is already used by another "
                f"{'' if other.is_active else 'inactive '}stall"
            )

        if item.id:
            stall = existing[item.id]
        elif other:
            # An old, switched off stall with this number is used again.
            stall = other
        else:
            stall = Stall(location_id=location_id)
            db.add(stall)

        if not item.id:
            stall.is_active = True

        stall.stall_number = number
        stall.total_table_count = item.total_table_count
        stall.pos_x = item.pos_x
        stall.pos_y = item.pos_y
        stall.width = item.width
        stall.height = item.height
        stall.rotation = item.rotation

    market.layout_width = data.layout_width
    market.layout_height = data.layout_height
    market.layout_items = [
        item.model_dump(mode="json", exclude_none=True)
        for item in data.layout_items
    ]

    try:
        db.commit()
    except IntegrityError:
        db.rollback()
        raise HTTPException(
            409,
            "This structure was changed by someone else. Open it again."
        )

    return layout_answer(db, market, None)
