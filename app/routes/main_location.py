
from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy import func
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.database import get_db
from app.models import MainLocation, Area, Location, User
from app.schemas.main_location import (
    MainLocationCreate,
    MainLocationUpdate,
    MainLocationResponse,
    MainLocationStatusUpdate
)
from app.schemas.area import AreaResponse
from app.security import require_roles


router = APIRouter(
    prefix="/main-locations",
    tags=["Main Locations"]
)

DUPLICATE_MESSAGE = "Main Location with this name already exists"


def check_duplicate_name(db: Session, name: str, exclude_id: int | None = None):
    query = db.query(MainLocation).filter(
        func.lower(MainLocation.name) == name.lower()
    )

    if exclude_id is not None:
        query = query.filter(MainLocation.id != exclude_id)

    if query.first():
        raise HTTPException(409, DUPLICATE_MESSAGE)


def save(db: Session, item: MainLocation):
    try:
        db.commit()
    except IntegrityError:
        # Two requests can pass the duplicate check at the same time.
        db.rollback()
        raise HTTPException(409, DUPLICATE_MESSAGE)

    db.refresh(item)
    return item


@router.post("/", response_model=MainLocationResponse, status_code=201)
def create_main_location(
        data: MainLocationCreate,
        db: Session = Depends(get_db),
        current_user: User = Depends(require_roles("MAIN_ADMIN"))
):
    check_duplicate_name(db, data.name)

    item = MainLocation(
        name=data.name.strip(),
        city=data.city.strip(),
        state=data.state.strip(),
        description=data.description,
        is_active=True
    )

    db.add(item)
    return save(db, item)


@router.get("/", response_model=list[MainLocationResponse])
def get_main_locations(
        db: Session = Depends(get_db),
        current_user: User = Depends(
            require_roles("MAIN_ADMIN", "SUB_ADMIN")
        )
):
    return db.query(MainLocation).order_by(
        MainLocation.name.asc()
    ).all()


@router.get("/{main_location_id}", response_model=MainLocationResponse)
def get_main_location(
        main_location_id: int,
        db: Session = Depends(get_db),
        current_user: User = Depends(
            require_roles("MAIN_ADMIN", "SUB_ADMIN")
        )
):
    item = db.query(MainLocation).filter(
        MainLocation.id == main_location_id
    ).first()

    if not item:
        raise HTTPException(404, "Main Location not found")

    return item


@router.put("/{main_location_id}", response_model=MainLocationResponse)
def update_main_location(
        main_location_id: int,
        data: MainLocationUpdate,
        db: Session = Depends(get_db),
        current_user: User = Depends(require_roles("MAIN_ADMIN"))
):
    item = db.query(MainLocation).filter(
        MainLocation.id == main_location_id
    ).first()

    if not item:
        raise HTTPException(404, "Main Location not found")

    update_data = data.model_dump(exclude_unset=True)

    if "name" in update_data:
        check_duplicate_name(db, update_data["name"], exclude_id=item.id)

    new_city = update_data.get("city", item.city)

    if new_city.casefold() != item.city.strip().casefold():
        areas = db.query(Area).filter(Area.main_location_id == item.id).all()

        if any(
            area.city.strip().casefold() != new_city.casefold()
            for area in areas
        ):
            raise HTTPException(
                400,
                "Cannot change city: this Main Location has Areas in another city"
            )

    for field, value in update_data.items():
        setattr(item, field, value)

    return save(db, item)


@router.patch("/{main_location_id}/status",
              response_model=MainLocationResponse)
def update_main_location_status(
        main_location_id: int,
        data: MainLocationStatusUpdate,
        db: Session = Depends(get_db),
        current_user: User = Depends(require_roles("MAIN_ADMIN"))
):
    item = db.query(MainLocation).filter(
        MainLocation.id == main_location_id
    ).first()

    if not item:
        raise HTTPException(404, "Main Location not found")

    item.is_active = data.is_active

    # Inactive Main Location: close bookings of its markets.
    if not data.is_active:
        markets = (
            db.query(Location)
            .join(Area, Location.area_id == Area.id)
            .filter(Area.main_location_id == item.id)
            .all()
        )

        for market in markets:
            market.is_booking_open = False

    db.commit()
    db.refresh(item)
    return item


@router.get("/{main_location_id}/areas",
            response_model=list[AreaResponse])
def get_main_location_areas(
        main_location_id: int,
        db: Session = Depends(get_db),
        current_user: User = Depends(
            require_roles("MAIN_ADMIN", "SUB_ADMIN")
        )
):
    item = db.query(MainLocation).filter(
        MainLocation.id == main_location_id
    ).first()

    if not item:
        raise HTTPException(404, "Main Location not found")

    return db.query(Area).filter(
        Area.main_location_id == main_location_id
    ).order_by(Area.area_name.asc()).all()
