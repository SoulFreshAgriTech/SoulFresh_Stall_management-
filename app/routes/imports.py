from pathlib import Path

from fastapi import APIRouter, Depends, File, HTTPException, Query, UploadFile
from fastapi.responses import JSONResponse, StreamingResponse
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.database import get_db
from app.models import User
from app.security import require_roles
from app.services.bazaar_import import (
    ImportFileError,
    create_template,
    import_bazaars
)


router = APIRouter(prefix="/imports", tags=["Import Excel or PDF"])

MAX_FILE_SIZE = 5 * 1024 * 1024


@router.get("/bazaars/template")
def download_bazaar_template(
        current_user: User = Depends(require_roles("MAIN_ADMIN"))
):
    return StreamingResponse(
        create_template(),
        media_type=(
            "application/vnd.openxmlformats-officedocument."
            "spreadsheetml.sheet"
        ),
        headers={
            "Content-Disposition":
                'attachment; filename="bazaar_import_template.xlsx"'
        }
    )


@router.post("/bazaars")
def import_bazaar_file(
        file: UploadFile = File(...),
        preview: bool = Query(
            default=False,
            description="true: only check the file. false: add the bazaars."
        ),
        db: Session = Depends(get_db),
        current_user: User = Depends(require_roles("MAIN_ADMIN"))
):
    extension = Path(file.filename or "").suffix.lower()

    if extension not in (".xlsx", ".pdf"):
        raise HTTPException(400, "Please upload an .xlsx or .pdf file")

    content = file.file.read(MAX_FILE_SIZE + 1)

    if len(content) > MAX_FILE_SIZE:
        raise HTTPException(413, "The file is larger than 5 MB")

    try:
        result = import_bazaars(db, content, extension, preview)
    except ImportFileError as error:
        db.rollback()
        raise HTTPException(400, str(error))
    except IntegrityError:
        db.rollback()
        raise HTTPException(
            409, "Some of this data was just added. Please import again."
        )

    # A preview always succeeds; a real import fails if a row has an error.
    if result["errors"] and not preview:
        return JSONResponse(status_code=422, content=result)

    return result
