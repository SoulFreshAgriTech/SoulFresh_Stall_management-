"""Import screen of the app: check a file first, then save the list."""
from fastapi import APIRouter, Depends, File, HTTPException, UploadFile
from pydantic import BaseModel, ConfigDict, Field, field_validator
from sqlalchemy.orm import Session

from app.database import get_db
from app.models import Location, User
from app.routes.locations import market_runs_on_day
from app.schemas.location import check_caretakers
from app.security import require_roles
from app.services.bazaar_file import DAYS, SavedBazaars, preview_file
from app.services.bazaar_import import ImportFileError
from app.services.places import NO_LOCATION, get_or_create_area


router = APIRouter(prefix="/locations/import", tags=["Import Excel or PDF"])

MAX_FILE_SIZE = 5 * 1024 * 1024
NO_ADDRESS = "Address not set"


class ImportItem(BaseModel):
    model_config = ConfigDict(str_strip_whitespace=True)

    existing_id: int | None = None
    name: str = Field(min_length=2, max_length=150)
    city: str = Field(default="", max_length=255)
    address: str | None = Field(default="", max_length=255)
    opening_days: list[str] = []
    caretakers: dict[str, str] = {}

    @field_validator("opening_days")
    @classmethod
    def real_days(cls, days):
        if set(days) - set(DAYS):
            raise ValueError("Use day names from MONDAY to SUNDAY")
        return days

    _caretakers = field_validator("caretakers")(check_caretakers)


class ImportSave(BaseModel):
    items: list[ImportItem] = Field(min_length=1, max_length=3000)


# 1. READ THE FILE. NOTHING IS SAVED
@router.post("/preview")
def preview_import(
        file: UploadFile = File(...),
        db: Session = Depends(get_db),
        current_user: User = Depends(require_roles("MAIN_ADMIN"))
):
    content = file.file.read(MAX_FILE_SIZE + 1)

    if len(content) > MAX_FILE_SIZE:
        raise HTTPException(413, "The file is larger than 5 MB")

    try:
        return preview_file(db, content)
    except ImportFileError as error:
        raise HTTPException(400, str(error))


# 2. SAVE THE CHECKED LIST. ALL OR NOTHING
@router.post("")
def save_import(
        data: ImportSave,
        db: Session = Depends(get_db),
        current_user: User = Depends(require_roles("MAIN_ADMIN"))
):
    added = updated = 0

    for item in data.items:
        city = "" if item.city == NO_LOCATION else item.city

        try:
            area = get_or_create_area(db, city) if city else None
        except HTTPException as error:
            db.rollback()
            raise HTTPException(
                error.status_code, f"{item.name}: {error.detail}"
            )

        if item.existing_id:
            market = db.get(Location, item.existing_id)

            if not market:
                db.rollback()
                raise HTTPException(404, f"{item.name} no longer exists")
        else:
            # The same bazaar twice, or saved since the preview
            query = db.query(Location).filter(
                Location.location_name == item.name,
                Location.area_id == area.id if area
                else Location.area_id.is_(None)
            )
            market = query.first()

        if market is None:
            db.add(Location(
                area_id=area.id if area else None,
                location_name=item.name,
                address=item.address or NO_ADDRESS,
                city=area.city if area else NO_LOCATION,
                opening_days=item.opening_days,
                caretakers=item.caretakers,
                is_active=True,
                is_booking_open=True
            ))
            db.flush()
            added += 1
            continue

        # Only adds: nothing that is saved already is removed or renamed.
        market.opening_days = [
            day for day in DAYS
            if day in item.opening_days
            or market_runs_on_day(market.opening_days, day.title())
        ]
        market.caretakers = {**(market.caretakers or {}), **item.caretakers}

        if market.area_id is None and area:
            market.area_id = area.id
            market.city = area.city

        if market.address == NO_ADDRESS and item.address:
            market.address = item.address

        db.flush()
        updated += 1

    db.commit()

    return {"added": added, "updated": updated}
