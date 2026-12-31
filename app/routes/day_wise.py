import re
from datetime import date as date_type

from fastapi import APIRouter, Depends, HTTPException, Query
from sqlalchemy import func
from sqlalchemy.orm import Session

from app.database import get_db
from app.models import Area, Booking, Location, MainLocation, Stall, User
from app.routes.locations import WEEK_DAYS, market_runs_on_day
from app.security import require_roles


router = APIRouter(prefix="/day-wise", tags=["Day-wise Bazaars"])

NO_CATEGORY = "Not set"


def stall_order(stall):
    # A2 comes before A10.
    return [
        (0, int(part), "") if part.isdigit() else (1, 0, part.casefold())
        for part in re.findall(r"[0-9]+|[^0-9]+", stall.stall_number)
    ]


@router.get("/")
def get_day_wise_bazaars(
        date: date_type | None = Query(
            default=None,
            description="YYYY-MM-DD. Today if left empty."
        ),
        main_location_id: int | None = None,
        area_id: int | None = None,
        city: str | None = None,
        db: Session = Depends(get_db),
        current_user: User = Depends(
            require_roles("MAIN_ADMIN", "SUB_ADMIN")
        )
):
    selected_date = date or date_type.today()
    selected_day = WEEK_DAYS[selected_date.weekday()]

    if main_location_id is not None and not db.get(
            MainLocation, main_location_id):
        raise HTTPException(404, "Main Location not found")

    if area_id is not None and not db.get(Area, area_id):
        raise HTTPException(404, "Area not found")

    # 1. Active bazaars, with the filters applied
    query = (
        db.query(Location, Area, MainLocation)
        .outerjoin(Area, Location.area_id == Area.id)
        .outerjoin(MainLocation, Area.main_location_id == MainLocation.id)
        .filter(Location.is_active == True)
    )

    if main_location_id is not None:
        query = query.filter(Area.main_location_id == main_location_id)

    if area_id is not None:
        query = query.filter(Location.area_id == area_id)

    if city and city.strip():
        query = query.filter(
            func.lower(Location.city) == city.strip().lower()
        )

    rows = query.order_by(Location.location_name.asc()).all()

    # 2. Number on each weekday tab
    days = [
        {
            "day": day,
            "bazaar_count": sum(
                market_runs_on_day(market.opening_days, day)
                for market, _, _ in rows
            )
        }
        for day in WEEK_DAYS
    ]

    # 3. Active stalls of the selected day's bazaars
    day_rows = [
        row for row in rows
        if market_runs_on_day(row[0].opening_days, selected_day)
    ]
    market_ids = [market.id for market, _, _ in day_rows]

    stalls_by_market = {market_id: [] for market_id in market_ids}
    booking_by_stall = {}

    if market_ids:
        stalls = db.query(Stall).filter(
            Stall.location_id.in_(market_ids),
            Stall.is_active == True
        ).all()

        for stall in sorted(stalls, key=stall_order):
            stalls_by_market[stall.location_id].append(stall)

        booking_by_stall = {
            stall_id: booking_id
            for stall_id, booking_id in db.query(
                Booking.stall_id, Booking.id
            ).filter(
                Booking.location_id.in_(market_ids),
                Booking.booking_date == selected_date,
                Booking.booking_status == "CONFIRMED"
            )
        }

    # 4. Bazaars and "What is sold"
    bazaars = []
    categories = {}

    for market, area, main_location in day_rows:
        stall_list = []

        for stall in stalls_by_market[market.id]:
            booking_id = booking_by_stall.get(stall.id)
            category = (stall.category or "").strip() or NO_CATEGORY

            total = categories.setdefault(
                category.casefold(),
                {"category": category, "total_stalls": 0, "booked_stalls": 0}
            )
            total["total_stalls"] += 1
            total["booked_stalls"] += booking_id is not None

            stall_list.append({
                "id": stall.id,
                "stall_number": stall.stall_number,
                "category": stall.category,
                "total_table_count": stall.total_table_count,
                "is_booked": booking_id is not None,
                "booking_id": booking_id
            })

        booked = sum(stall["is_booked"] for stall in stall_list)

        bazaars.append({
            "id": market.id,
            "location_name": market.location_name,
            "address": market.address,
            "city": market.city,
            "market_type": market.market_type,
            "layout_type": market.layout_type or "ROW",
            "opening_days": market.opening_days,
            "is_booking_open": market.is_booking_open,
            "area_id": area.id if area else None,
            "area_name": area.area_name if area else None,
            "main_location_id": main_location.id if main_location else None,
            "main_location_name": main_location.name if main_location else None,
            "total_stalls": len(stall_list),
            "booked_stalls": booked,
            "free_stalls": len(stall_list) - booked,
            "stalls": stall_list
        })

    total_stalls = sum(bazaar["total_stalls"] for bazaar in bazaars)
    booked_stalls = sum(bazaar["booked_stalls"] for bazaar in bazaars)

    return {
        "date": selected_date,
        "day": selected_day,
        "days": days,
        "summary": {
            "total_bazaars": len(bazaars),
            "total_stalls": total_stalls,
            "booked_stalls": booked_stalls,
            "free_stalls": total_stalls - booked_stalls
        },
        "categories": sorted(
            categories.values(),
            # "Not set" is always last.
            key=lambda item: (
                item["category"] == NO_CATEGORY, item["category"].casefold()
            )
        ),
        "bazaars": bazaars
    }
