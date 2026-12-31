
from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy import func
from sqlalchemy.orm import Session

from app.database import get_db
from app.models import Area, User, Location, MainLocation
from app.schemas.area import (
    AreaCreate,
    AreaUpdate,
    AreaResponse,
    AreaStatusUpdate
)
from app.security import require_roles


router = APIRouter(prefix="/areas", tags=["Areas"])


def validate_main_location(db: Session, main_location_id: int):
    main_location = db.query(MainLocation).filter(
        MainLocation.id == main_location_id
    ).first()

    if not main_location:
        raise HTTPException(404, "Main Location not found")

    if not main_location.is_active:
        raise HTTPException(
            400,
            "Cannot assign Area to an inactive Main Location"
        )

    return main_location


def check_same_city(main_location: MainLocation, city: str):
    if main_location.city.strip().casefold() != city.strip().casefold():
        raise HTTPException(
            400,
            "Area city must match the selected Main Location's city"
        )


def check_duplicate_area(
        db: Session,
        main_location_id: int,
        area_name: str,
        exclude_id: int | None = None
):
    query = db.query(Area).filter(
        Area.main_location_id == main_location_id,
        func.lower(Area.area_name) == area_name.lower()
    )

    if exclude_id is not None:
        query = query.filter(Area.id != exclude_id)

    if query.first():
        raise HTTPException(
            409,
            "Area with this name already exists in this Main Location"
        )


@router.post("/", response_model=AreaResponse, status_code=201)
def create_area(
        area_data: AreaCreate,
        db: Session = Depends(get_db),
        current_user: User = Depends(require_roles("MAIN_ADMIN"))
):
    main_location = validate_main_location(db, area_data.main_location_id)
    check_same_city(main_location, area_data.city)
    check_duplicate_area(db, main_location.id, area_data.area_name)

    new_area = Area(
        main_location_id=area_data.main_location_id,
        area_name=area_data.area_name.strip(),
        city=area_data.city.strip(),
        state=area_data.state.strip(),
        description=area_data.description,
        is_active=True
    )

    db.add(new_area)
    db.commit()
    db.refresh(new_area)
    return new_area


@router.get("/", response_model=list[AreaResponse])
def get_areas(
        main_location_id: int | None = None,
        db: Session = Depends(get_db),
        current_user: User = Depends(
            require_roles("MAIN_ADMIN", "SUB_ADMIN")
        )
):
    query = db.query(Area)

    if main_location_id is not None:
        query = query.filter(
            Area.main_location_id == main_location_id
        )

    return query.order_by(Area.area_name.asc()).all()


@router.get("/{area_id}", response_model=AreaResponse)
def get_area(
        area_id: int,
        db: Session = Depends(get_db),
        current_user: User = Depends(
            require_roles("MAIN_ADMIN", "SUB_ADMIN")
        )
):
    area = db.query(Area).filter(Area.id == area_id).first()

    if not area:
        raise HTTPException(404, "Area not found")

    return area


@router.put("/{area_id}", response_model=AreaResponse)
def update_area(
        area_id: int,
        area_data: AreaUpdate,
        db: Session = Depends(get_db),
        current_user: User = Depends(require_roles("MAIN_ADMIN"))
):
    area = db.query(Area).filter(Area.id == area_id).first()

    if not area:
        raise HTTPException(404, "Area not found")

    update_data = area_data.model_dump(exclude_unset=True)

    new_main_id = update_data.get("main_location_id", area.main_location_id)
    new_name = update_data.get("area_name", area.area_name)
    new_city = update_data.get("city", area.city)

    main_changed = new_main_id != area.main_location_id
    name_changed = new_name.casefold() != area.area_name.strip().casefold()
    city_changed = new_city.casefold() != area.city.strip().casefold()

    if new_main_id is None and area.main_location_id is not None:
        raise HTTPException(
            400,
            "Area must stay linked to a Main Location"
        )

    if update_data.get("main_location_id") is not None:
        validate_main_location(db, new_main_id)

    if new_main_id is not None:
        if main_changed or city_changed:
            main_location = db.query(MainLocation).filter(
                MainLocation.id == new_main_id
            ).first()
            check_same_city(main_location, new_city)

        if main_changed or name_changed:
            check_duplicate_area(db, new_main_id, new_name, exclude_id=area.id)

    if city_changed:
        markets = db.query(Location).filter(Location.area_id == area.id).all()

        if any(
            market.city.strip().casefold() != new_city.casefold()
            for market in markets
        ):
            raise HTTPException(
                400,
                "Cannot change city: this Area has Markets in another city"
            )

    for field, value in update_data.items():
        setattr(area, field, value)

    db.commit()
    db.refresh(area)
    return area


@router.patch("/{area_id}/status", response_model=AreaResponse)
def update_area_status(
        area_id: int,
        status_data: AreaStatusUpdate,
        db: Session = Depends(get_db),
        current_user: User = Depends(require_roles("MAIN_ADMIN"))
):
    area = db.query(Area).filter(Area.id == area_id).first()

    if not area:
        raise HTTPException(404, "Area not found")

    area.is_active = status_data.is_active

    if not status_data.is_active:
        markets = db.query(Location).filter(
            Location.area_id == area.id
        ).all()

        for market in markets:
            market.is_booking_open = False

    db.commit()
    db.refresh(area)
    return area
