
from datetime import date

from fastapi import APIRouter, Depends, HTTPException, Query
from fastapi.responses import StreamingResponse
from sqlalchemy.orm import Session

from app.database import get_db
from app.security import require_roles
from app.services.excel_export import (
    SHEET_NAMES,
    create_excel_export,
)


router = APIRouter(
    prefix="/exports",
    tags=["Excel Export"],
)


@router.get("/sheets")
def get_export_sheets(
        current_user=Depends(
            require_roles("MAIN_ADMIN", "SUB_ADMIN")
        ),
):
    return {
        "available_sheets": SHEET_NAMES,
        "total_sheets": len(SHEET_NAMES),
    }


@router.get("/excel")
def export_excel(
        sheets: list[str] | None = Query(default=None),
        download_all: bool = Query(default=False),
        start_date: date | None = None,
        end_date: date | None = None,
        db: Session = Depends(get_db),
        current_user=Depends(
            require_roles("MAIN_ADMIN", "SUB_ADMIN")
        ),
):
    if start_date and end_date and start_date > end_date:
        raise HTTPException(
            status_code=400,
            detail="Start date cannot be greater than end date",
        )

    if download_all:
        selected_sheets = SHEET_NAMES
    else:
        selected_sheets = sheets or []

    if not selected_sheets:
        raise HTTPException(
            status_code=400,
            detail="Select at least one sheet or use download_all=true",
        )

    invalid = set(selected_sheets) - set(SHEET_NAMES)
    if invalid:
        raise HTTPException(
            status_code=400,
            detail=f"Invalid sheet names: {', '.join(sorted(invalid))}",
        )

    # Remove duplicates while preserving the requested order.
    selected_sheets = list(dict.fromkeys(selected_sheets))

    try:
        excel_file = create_excel_export(
            db=db,
            selected_sheets=selected_sheets,
            start_date=start_date,
            end_date=end_date,
        )
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc))

    filename = (
        "stall_management_all_reports.xlsx"
        if download_all
        else "stall_management_selected_reports.xlsx"
    )

    return StreamingResponse(
        excel_file,
        media_type=(
            "application/vnd.openxmlformats-officedocument."
            "spreadsheetml.sheet"
        ),
        headers={
            "Content-Disposition": f'attachment; filename="{filename}"'
        },
    )
