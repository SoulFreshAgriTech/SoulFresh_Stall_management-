from fastapi import APIRouter, Depends, HTTPException, Query
from sqlalchemy.orm import Session
from sqlalchemy import func

from app.database import get_db
from app.models import Location, User, Area, Stall, MainLocation

from app.schemas.location import (
    LocationCreate,
    LocationUpdate,
    LocationResponse,
    LocationStatusUpdate,
    BookingStatusUpdate,
    LocationAreaUpdate
)

from app.security import require_roles
from app.services.places import (
    NO_LOCATION,
    get_or_create_area,
    place_text,
    same_place
)


router = APIRouter(
    prefix="/locations",
    tags=["Markets"]
)

# WEEK DAYS
WEEK_DAYS = [
    "Monday",
    "Tuesday",
    "Wednesday",
    "Thursday",
    "Friday",
    "Saturday",
    "Sunday"
]


# NORMALIZE DAY NAME
def normalize_day(day):
    if not isinstance(day, str):
        return None

    value = day.strip().casefold()

    day_mapping = {
        "monday": "Monday",
        "mon": "Monday",

        "tuesday": "Tuesday",
        "tue": "Tuesday",
        "tues": "Tuesday",

        "wednesday": "Wednesday",
        "wed": "Wednesday",

        "thursday": "Thursday",
        "thu": "Thursday",
        "thur": "Thursday",
        "thurs": "Thursday",

        "friday": "Friday",
        "fri": "Friday",

        "saturday": "Saturday",
        "sat": "Saturday",

        "sunday": "Sunday",
        "sun": "Sunday"
    }

    return day_mapping.get(value)


# CHECK WHETHER MARKET RUNS ON SELECTED DAY
def market_runs_on_day(opening_days, selected_day):

    if not opening_days:
        return False

    if isinstance(opening_days, str):
        opening_days = [opening_days]

    if not isinstance(opening_days, list):
        return False

    normalized_days = [
        normalize_day(day)
        for day in opening_days
    ]

    return selected_day in normalized_days


# OPENING DAYS MUST BE REAL WEEK DAYS
def validate_opening_days(opening_days):
    invalid_days = [
        day for day in (opening_days or [])
        if normalize_day(day) is None
    ]

    if invalid_days:
        raise HTTPException(
            400,
            f"Invalid opening day: {', '.join(invalid_days)}. "
            "Use Monday to Sunday."
        )


# IS THE MAIN LOCATION ABOVE THIS AREA ACTIVE?
# Old areas that are not linked to a Main Location yet are allowed.

def validate_market_hierarchy(
        db: Session,
        main_location_id: int | None,
        area_id: int,
        market_city: str
):
    # Not sent: use the Main Location that the Area belongs to
    if main_location_id is None:
        area = db.query(Area).filter(Area.id == area_id).first()

        if not area:
            raise HTTPException(404, "Area not found")

        if area.main_location_id is None:
            raise HTTPException(
                400,
                "Link this Area to a Main Location first"
            )

        main_location_id = area.main_location_id

    main_location = db.query(MainLocation).filter(
        MainLocation.id == main_location_id
    ).first()

    if not main_location:
        raise HTTPException(
            status_code=404,
            detail="Main Location not found"
        )

    if not main_location.is_active:
        raise HTTPException(
            status_code=400,
            detail="Cannot create or assign market under inactive Main Location"
        )

    area = db.query(Area).filter(
        Area.id == area_id
    ).first()

    if not area:
        raise HTTPException(
            status_code=404,
            detail="Area not found"
        )

    if not area.is_active:
        raise HTTPException(
            status_code=400,
            detail="Cannot create or assign market under inactive Area"
        )

    if area.main_location_id != main_location_id:
        raise HTTPException(
            status_code=400,
            detail="Selected Area does not belong to the selected Main Location"
        )

    if area.city.strip().casefold() != market_city.strip().casefold():
        raise HTTPException(
            status_code=400,
            detail="Market city must match the selected Area's city"
        )

    return area

def main_location_is_active(db: Session, area: Area) -> bool:
    if area.main_location_id is None:
        return True

    main_location = db.query(MainLocation).filter(
        MainLocation.id == area.main_location_id
    ).first()

    return main_location is not None and main_location.is_active

# GET DAY-WISE MARKET COUNT
@router.get("/days/summary")
def get_market_days_summary(
        city: str = Query(default="Pune", min_length=2),
        db: Session = Depends(get_db),
        current_user: User = Depends(
            require_roles("MAIN_ADMIN", "SUB_ADMIN")
        )
):

    markets = db.query(Location).filter(
        func.lower(Location.city) == city.strip().lower(),
        Location.is_active == True
    ).all()

    summary = []

    for day in WEEK_DAYS:

        day_markets = [
            market
            for market in markets
            if market_runs_on_day(
                market.opening_days,
                day
            )
        ]

        summary.append({
            "day": day,
            "market_count": len(day_markets)
        })

    return {
        "city": city.strip(),
        "total_active_markets": len(markets),
        "days": summary
    }

# GET MARKETS RUNNING ON SELECTED DAY
@router.get("/day/{day}")
def get_markets_by_day(
        day: str,
        city: str = Query(default="Pune", min_length=2),
        db: Session = Depends(get_db),
        current_user: User = Depends(
            require_roles("MAIN_ADMIN", "SUB_ADMIN")
        )
):

    selected_day = normalize_day(day)

    if selected_day is None:
        raise HTTPException(
            status_code=400,
            detail="Invalid day. Use Monday to Sunday."
        )

    markets = db.query(Location).filter(
        func.lower(Location.city) == city.strip().lower(),
        Location.is_active == True
    ).order_by(
        Location.location_name.asc()
    ).all()

    selected_markets = [
        market
        for market in markets
        if market_runs_on_day(
            market.opening_days,
            selected_day
        )
    ]

    result = []

    for market in selected_markets:

        stalls = db.query(Stall).filter(
            Stall.location_id == market.id
        ).all()

        active_stalls = [
            stall for stall in stalls
            if stall.is_active
        ]

        result.append({
            "id": market.id,
            "location_name": market.location_name,
            "address": market.address,
            "city": market.city,
            "opening_days": market.opening_days,
            "layout_type": market.layout_type,
            "market_type": market.market_type,
            "is_booking_open": market.is_booking_open,
            "total_stalls": len(stalls),
            "active_stalls": len(active_stalls),
            "inactive_stalls": len(stalls) - len(active_stalls)
        })

    return {
        "day": selected_day,
        "city": city.strip(),
        "market_count": len(result),
        "markets": result
    }

# CREATE MARKET - MAIN ADMIN ONLY
@router.post("/", response_model=LocationResponse, status_code=201)
def create_location(
        location_data: LocationCreate,
        db: Session = Depends(get_db),
        current_user: User = Depends(require_roles("MAIN_ADMIN"))
):
    # The app sends only the place, such as "Shivajinagar, PMC"
    if location_data.area_id is None:
        area = get_or_create_area(db, location_data.city)
        location_data.area_id = area.id
        location_data.city = area.city

    validate_market_hierarchy(
        db=db,
        main_location_id=location_data.main_location_id,
        area_id=location_data.area_id,
        market_city=location_data.city
    )

    validate_opening_days(location_data.opening_days)

    new_location = Location(
        area_id=location_data.area_id,
        location_name=location_data.location_name,
        address=location_data.address,
        city=location_data.city,
        market_type=location_data.market_type,
        opening_days=location_data.opening_days,
        layout_type=location_data.layout_type,
        caretakers=location_data.caretakers,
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


# GET ALL MARKETS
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


# GET MARKETS UNDER ONE AREA
# Keep this route before /{location_id}.
@router.get(
    "/area/{area_id}",
    response_model=list[LocationResponse]
)
def get_markets_by_area(
        area_id: int,
        db: Session = Depends(get_db),
        current_user: User = Depends(
            require_roles("MAIN_ADMIN", "SUB_ADMIN")
        )
):
    area = db.query(Area).filter(
        Area.id == area_id
    ).first()

    if not area:
        raise HTTPException(404, "Area not found")

    return db.query(Location).filter(
        Location.area_id == area_id
    ).order_by(
        Location.location_name.asc()
    ).all()


# GET ONE MARKET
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
        raise HTTPException(404, "Market not found")

    return location


# GET COMPLETE MARKET DETAILS
@router.get("/{location_id}/details")
def get_market_details(
        location_id: int,
        db: Session = Depends(get_db),
        current_user: User = Depends(
            require_roles("MAIN_ADMIN", "SUB_ADMIN")
        )
):
    market = db.query(Location).filter(
        Location.id == location_id
    ).first()

    if not market:
        raise HTTPException(404, "Market not found")

    area = None

    if market.area_id is not None:
        area = db.query(Area).filter(
            Area.id == market.area_id
        ).first()

    stalls = db.query(Stall).filter(
        Stall.location_id == market.id
    ).order_by(
        Stall.stall_number.asc()
    ).all()

    active_stalls = [
        stall for stall in stalls if stall.is_active
    ]

    total_tables = sum(
        stall.total_table_count for stall in active_stalls
    )

    return {
        "market": {
            "id": market.id,
            "area_id": market.area_id,
            "location_name": market.location_name,
            "address": market.address,
            "city": market.city,
            "market_type": market.market_type,
            "opening_days": market.opening_days,
            "layout_type": market.layout_type,
            "planned_opening_date": market.planned_opening_date,
            "actual_opening_date": market.actual_opening_date,
            "is_active": market.is_active,
            "is_booking_open": market.is_booking_open
        },
        "area": (
            {
                "id": area.id,
                "area_name": area.area_name,
                "city": area.city,
                "state": area.state
            }
            if area else None
        ),
        "summary": {
            "total_stalls": len(stalls),
            "active_stalls": len(active_stalls),
            "inactive_stalls": len(stalls) - len(active_stalls),
            "total_tables_in_active_stalls": total_tables
        },
        "stalls": [
            {
                "id": stall.id,
                "stall_number": stall.stall_number,
                "stall_size": stall.stall_size,
                "category": stall.category,
                "total_table_count": stall.total_table_count,
                "is_active": stall.is_active
            }
            for stall in stalls
        ]
    }


# UPDATE MARKET - MAIN ADMIN ONLY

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
        raise HTTPException(404, "Market not found")

    update_data = location_data.model_dump(exclude_unset=True)

    # An imported bazaar may be edited before its location is known.
    no_place_yet = (
        location.area_id is None
        and update_data.get("area_id") is None
        and location.city == update_data["city"] == NO_LOCATION
    )

    # The app sends only the place, such as "Shivajinagar, PMC"
    if update_data.get("area_id") is None and not no_place_yet:
        update_data.pop("area_id", None)
        old_area = (
            db.get(Area, location.area_id) if location.area_id else None
        )
        old_main_location = (
            db.get(MainLocation, old_area.main_location_id)
            if old_area and old_area.main_location_id else None
        )
        place = update_data["city"]

        if old_main_location and (
                place.casefold() == location.city.strip().casefold()
                or same_place(
                    place, place_text(location, old_area, old_main_location)
                )
        ):
            update_data["city"] = location.city
        else:
            area = get_or_create_area(db, place)
            update_data["area_id"] = area.id
            update_data["city"] = area.city

    new_area_id = update_data.get("area_id", location.area_id)

    new_main_location_id = update_data.get("main_location_id")

    if new_main_location_id is None:
        if new_area_id is not None:
            area = db.query(Area).filter(
                Area.id == new_area_id
            ).first()

            if not area:
                raise HTTPException(404, "Area not found")

            new_main_location_id = area.main_location_id

    if not no_place_yet:
        if new_area_id is None or new_main_location_id is None:
            raise HTTPException(
                400,
                "Market must be linked to an Area under a Main Location"
            )

        new_city = update_data.get("city", location.city)

        validate_market_hierarchy(
            db=db,
            main_location_id=new_main_location_id,
            area_id=new_area_id,
            market_city=new_city
        )

    validate_opening_days(update_data.get("opening_days"))

    update_data.pop("main_location_id", None)

    for field in ["location_name", "address", "city"]:
        if field in update_data:
            update_data[field] = update_data[field].strip()

    for field, value in update_data.items():
        setattr(location, field, value)

    try:
        db.commit()
        db.refresh(location)
        return location

    except Exception:
        db.rollback()
        raise


# ACTIVATE / DEACTIVATE MARKET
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
        raise HTTPException(404, "Market not found")

    location.is_active = status_data.is_active

    if not status_data.is_active:
        location.is_booking_open = False

    try:
        db.commit()
        db.refresh(location)
        return location

    except Exception:
        db.rollback()
        raise


# OPEN / CLOSE BOOKINGS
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
        raise HTTPException(404, "Market not found")

    if status_data.is_booking_open and not location.is_active:
        raise HTTPException(
            400,
            "Inactive market cannot accept bookings"
        )

    if status_data.is_booking_open and location.area_id is not None:
        area = db.query(Area).filter(
            Area.id == location.area_id
        ).first()

        if not area or not area.is_active:
            raise HTTPException(
                400,
                "Market's area is inactive; bookings cannot be opened"
            )

        if not main_location_is_active(db, area):
            raise HTTPException(
                400,
                "Market's Main Location is inactive; bookings cannot be opened"
            )

    location.is_booking_open = status_data.is_booking_open

    try:
        db.commit()
        db.refresh(location)
        return location

    except Exception:
        db.rollback()
        raise


# ASSIGN MARKET TO AN AREA - MAIN ADMIN ONLY
@router.patch("/{location_id}/area", response_model=LocationResponse)
def assign_market_to_area(
        location_id: int,
        area_data: LocationAreaUpdate,
        db: Session = Depends(get_db),
        current_user: User = Depends(require_roles("MAIN_ADMIN"))
):
    market = db.query(Location).filter(
        Location.id == location_id
    ).first()

    if not market:
        raise HTTPException(404, "Market not found")

    area = db.query(Area).filter(
        Area.id == area_data.area_id
    ).first()

    if not area:
        raise HTTPException(404, "Area not found")

    if not area.is_active:
        raise HTTPException(400, "Cannot assign market to inactive area")

    if not main_location_is_active(db, area):
        raise HTTPException(
            400,
            "Cannot assign market to inactive Main Location"
        )

    if area.city.strip().casefold() != market.city.strip().casefold():
        raise HTTPException(
            400,
            "Market city must match the selected area's city"
        )

    market.area_id = area.id

    try:
        db.commit()
        db.refresh(market)
        return market

    except Exception:
        db.rollback()
        raise