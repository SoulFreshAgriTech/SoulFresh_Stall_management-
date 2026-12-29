
from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy.orm import Session

from app.database import get_db
from app.models import Stall, Location, User
from app.schemas.stall import (
    StallCreate,
    StallUpdate,
    StallStatusUpdate,
    StallResponse
)
from app.security import require_roles

router = APIRouter(
    prefix="/stalls",
    tags=["Stalls"]
)


# 1. ADD NEW STALL - MAIN ADMIN ONLY
@router.post("/", response_model=StallResponse, status_code=201)
def create_stall(
        data: StallCreate,
        db: Session = Depends(get_db),
        current_user: User = Depends(require_roles("MAIN_ADMIN"))
):
    location = db.query(Location).filter(
        Location.id == data.location_id
    ).first()

    if not location:
        raise HTTPException(404, "Location not found")

    if not location.is_active:
        raise HTTPException(
            400,
            "Cannot add stall to inactive location"
        )

    existing = db.query(Stall).filter(
        Stall.location_id == data.location_id,
        Stall.stall_number == data.stall_number.strip()
    ).first()

    if existing:
        raise HTTPException(
            409,
            "Stall number already exists in this location"
        )

    new_stall = Stall(
        location_id=data.location_id,
        stall_number=data.stall_number.strip(),
        stall_size=data.stall_size,
        category=data.category,
        total_table_count=data.total_table_count,
        is_active=True
    )

    try:
        db.add(new_stall)
        db.commit()
        db.refresh(new_stall)
        return new_stall
    except Exception:
        db.rollback()
        raise


# 2. VIEW ALL STALLS - BOTH ROLES
@router.get("/", response_model=list[StallResponse])
def get_all_stalls(
        db: Session = Depends(get_db),
        current_user: User = Depends(
            require_roles("MAIN_ADMIN", "SUB_ADMIN")
        )
):
    return db.query(Stall).order_by(
        Stall.id.desc()
    ).all()


# 3. VIEW STALLS BY LOCATION - BOTH ROLES
@router.get(
    "/location/{location_id}",
    response_model=list[StallResponse]
)
def get_stalls_by_location(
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

    return db.query(Stall).filter(
        Stall.location_id == location_id
    ).order_by(Stall.stall_number).all()


# 4. VIEW SINGLE STALL - BOTH ROLES
@router.get("/{stall_id}", response_model=StallResponse)
def get_stall(
        stall_id: int,
        db: Session = Depends(get_db),
        current_user: User = Depends(
            require_roles("MAIN_ADMIN", "SUB_ADMIN")
        )
):
    stall = db.query(Stall).filter(
        Stall.id == stall_id
    ).first()

    if not stall:
        raise HTTPException(404, "Stall not found")

    return stall


# 5. EDIT STALL - MAIN ADMIN ONLY
@router.put("/{stall_id}", response_model=StallResponse)
def update_stall(
        stall_id: int,
        data: StallUpdate,
        db: Session = Depends(get_db),
        current_user: User = Depends(require_roles("MAIN_ADMIN"))
):
    stall = db.query(Stall).filter(
        Stall.id == stall_id
    ).first()

    if not stall:
        raise HTTPException(404, "Stall not found")

    existing = db.query(Stall).filter(
        Stall.location_id == stall.location_id,
        Stall.stall_number == data.stall_number.strip(),
        Stall.id != stall_id
    ).first()

    if existing:
        raise HTTPException(
            409,
            "Stall number already exists in this location"
        )

    stall.stall_number = data.stall_number.strip()
    stall.stall_size = data.stall_size
    stall.category = data.category
    stall.total_table_count = data.total_table_count

    try:
        db.commit()
        db.refresh(stall)
        return stall
    except Exception:
        db.rollback()
        raise


# 6. ACTIVATE / DEACTIVATE STALL - MAIN ADMIN ONLY
@router.patch("/{stall_id}/status", response_model=StallResponse)
def update_stall_status(
        stall_id: int,
        data: StallStatusUpdate,
        db: Session = Depends(get_db),
        current_user: User = Depends(require_roles("MAIN_ADMIN"))
):
    stall = db.query(Stall).filter(
        Stall.id == stall_id
    ).first()

    if not stall:
        raise HTTPException(404, "Stall not found")

    if data.is_active:
        location = db.query(Location).filter(
            Location.id == stall.location_id
        ).first()

        if not location or not location.is_active:
            raise HTTPException(
                400,
                "Cannot activate stall under inactive location"
            )

    stall.is_active = data.is_active

    try:
        db.commit()
        db.refresh(stall)
        return stall
    except Exception:
        db.rollback()
        raise
