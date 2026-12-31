"""
Read bazaars from an Excel or PDF table and add them to the database.

Several rows can describe the same bazaar (for example one row for the
vegetable stalls and one for the fruit stalls). They are joined together.
"""
import re
from io import BytesIO

import pdfplumber
from openpyxl import Workbook, load_workbook
from openpyxl.styles import Font, PatternFill
from pydantic import ValidationError
from sqlalchemy import func
from sqlalchemy.orm import Session

from app.models import Area, Location, MainLocation, Stall
from app.routes.locations import WEEK_DAYS, normalize_day
from app.schemas.area import AreaCreate
from app.schemas.location import LocationCreate
from app.schemas.main_location import MainLocationCreate
from app.schemas.stall import StallCreate


MAX_ROWS = 2000
MAX_STALLS_PER_BAZAAR = 500

# field: (heading in the template, required, other headings we accept)
COLUMNS = {
    "main_location": ("Main Location", True, ["main location name"]),
    "area": ("Area", True, ["area name"]),
    "bazaar": ("Bazaar", True, [
        "bazaar name", "bazar", "bazar name", "market", "market name"
    ]),
    "address": ("Address", True, ["bazaar address", "market address"]),
    "city": ("City", True, []),
    "opening_days": ("Opening Days", True, [
        "opening day", "day", "days", "bazaar day", "market day"
    ]),
    "layout_type": ("Shape", False, ["layout", "layout type"]),
    "market_type": ("Market Type", False, ["type"]),
    "stalls": ("Stalls", False, [
        "stall", "stall number", "stall numbers", "stall no"
    ]),
    "category": ("Category", False, ["stall category"]),
    "tables": ("Tables Per Stall", False, ["tables", "table count"]),
}


class ImportFileError(ValueError):
    """The file itself cannot be used."""


def _text(value):
    if value is None:
        return ""

    if isinstance(value, float) and value.is_integer():
        value = int(value)

    return re.sub(r"\s+", " ", str(value)).strip()


def _heading(value):
    words = re.sub(r"[^a-z0-9]+", " ", _text(value).casefold())
    return words.strip()


HEADINGS = {
    _heading(name): field
    for field, (title, _, others) in COLUMNS.items()
    for name in [title, *others]
}


# ------------------------------------------------------------ read the file

def _excel_tables(content):
    try:
        workbook = load_workbook(
            BytesIO(content), read_only=True, data_only=True
        )
    except Exception:
        raise ImportFileError("This Excel file could not be opened")

    try:
        for sheet in workbook.worksheets:
            yield f"Sheet {sheet.title}", sheet.iter_rows(values_only=True)
    finally:
        workbook.close()


def _pdf_tables(content):
    try:
        pdf = pdfplumber.open(BytesIO(content))
    except Exception:
        raise ImportFileError("This PDF file could not be opened")

    with pdf:
        for page_number, page in enumerate(pdf.pages, start=1):
            for table in page.extract_tables():
                yield f"Page {page_number}", table


def _header_columns(row):
    """Return {column position: field} if this row is a heading row."""
    found = {}

    for position, value in enumerate(row):
        field = HEADINGS.get(_heading(value))

        if field and field not in found.values():
            found[position] = field

    required = {field for field, column in COLUMNS.items() if column[1]}
    return found if required <= set(found.values()) else None


def read_rows(content, extension):
    is_pdf = extension == ".pdf"
    tables = _pdf_tables(content) if is_pdf else _excel_tables(content)

    rows = []
    header = None

    for source, table in tables:
        # A PDF table may continue on the next page without its headings.
        if not is_pdf:
            header = None

        for row_number, row in enumerate(table, start=1):
            new_header = _header_columns(row)

            if new_header:
                header = new_header
                header_width = len(row)
                continue

            if header is None or not any(_text(value) for value in row):
                continue

            if is_pdf and len(row) != header_width:
                raise ImportFileError(
                    f"{source}: a table has different columns from the first "
                    "table. Please use the Excel template instead."
                )

            values = {field: "" for field in COLUMNS}

            for position, field in header.items():
                if position < len(row):
                    values[field] = _text(row[position])

            if any(values.values()):
                rows.append((f"{source}, row {row_number}", values))

            if len(rows) > MAX_ROWS:
                raise ImportFileError(
                    f"The file has more than {MAX_ROWS} rows. Please split it."
                )

    if not rows:
        required = [title for title, needed, _ in COLUMNS.values() if needed]
        message = (
            "No bazaar table was found. The table needs these headings: "
            + ", ".join(required)
        )

        if is_pdf:
            message += (
                ". Scanned or photographed PDFs cannot be read; "
                "please use the Excel template."
            )

        raise ImportFileError(message)

    return rows


# ---------------------------------------------------------- check the values

def parse_days(text):
    """'Mon, Thu' -> ['Monday', 'Thursday']. 'Daily' means every day."""
    if text.casefold() in ("daily", "all", "all days", "every day"):
        return list(WEEK_DAYS)

    names = [
        name for name in re.split(r"[,;/&\s]+|\band\b", text) if name
    ]
    days = {normalize_day(name.strip(".")) for name in names}

    if not names or None in days:
        raise ValueError(
            f"Opening Days '{text}' is not valid. "
            "Use names like Monday, Thursday or Daily"
        )

    return [day for day in WEEK_DAYS if day in days]


def parse_stalls(text):
    """'A1-A3, B5' -> ['A1', 'A2', 'A3', 'B5']"""
    numbers = []

    for part in re.split(r"[,;]+", text):
        part = part.strip()

        if not part:
            continue

        match = re.fullmatch(
            r"([^\d\s-]*)\s*([0-9]{1,6})\s*(?:-|–|to)\s*([^\d\s-]*)\s*([0-9]{1,6})",
            part,
            re.IGNORECASE
        )

        if not match:
            numbers.append(part)
            continue

        prefix, first, last_prefix, last = match.groups()

        if last_prefix and last_prefix.casefold() != prefix.casefold():
            raise ValueError(f"Stall range '{part}' is not valid")

        if int(last) < int(first):
            raise ValueError(f"Stall range '{part}' goes backwards")

        if int(last) - int(first) >= MAX_STALLS_PER_BAZAAR:
            raise ValueError(f"Stall range '{part}' is too large")

        width = len(first) if first.startswith("0") else 0
        numbers += [
            f"{prefix}{str(number).zfill(width)}"
            for number in range(int(first), int(last) + 1)
        ]

    return numbers


def _schema_errors(schema, titles, **values):
    try:
        schema(**values)
        return []
    except ValidationError as error:
        return [
            f"{titles.get(item['loc'][0], item['loc'][0])}: {item['msg']}"
            for item in error.errors()
        ]


def _check_row(values):
    """Return (clean values, list of errors) for one row."""
    errors = [
        f"{title} is missing"
        for field, (title, required, _) in COLUMNS.items()
        if required and not values[field]
    ]

    if errors:
        return None, errors

    clean = dict(values)
    clean["layout_type"] = values["layout_type"].upper() or None
    clean["market_type"] = values["market_type"] or None
    clean["category"] = values["category"] or None

    try:
        clean["opening_days"] = parse_days(values["opening_days"])
    except ValueError as error:
        errors.append(str(error))
        clean["opening_days"] = []

    try:
        clean["stalls"] = parse_stalls(values["stalls"])
    except ValueError as error:
        errors.append(str(error))
        clean["stalls"] = []

    tables = values["tables"] or "1"

    if tables.isascii() and tables.isdigit() and 1 <= int(tables) <= 1000:
        clean["tables"] = int(tables)
    else:
        errors.append("Tables Per Stall must be a whole number from 1 to 1000")

    if clean["market_type"] and len(clean["market_type"]) > 20:
        errors.append("Market Type can have at most 20 characters")

    if clean["category"] and len(clean["category"]) > 100:
        errors.append("Category can have at most 100 characters")

    city = clean["city"]
    errors += _schema_errors(
        MainLocationCreate, {"name": "Main Location", "city": "City"},
        name=clean["main_location"], city=city
    )
    errors += _schema_errors(
        AreaCreate, {"area_name": "Area", "city": "City"},
        main_location_id=1, area_name=clean["area"], city=city
    )
    errors += _schema_errors(
        LocationCreate,
        {
            "location_name": "Bazaar", "address": "Address",
            "city": "City", "layout_type": "Shape"
        },
        area_id=1, location_name=clean["bazaar"], address=clean["address"],
        city=city, layout_type=clean["layout_type"]
    )

    for number in clean["stalls"]:
        if len(number) > 30:
            errors.append(f"Stall number '{number[:30]}...' is too long")

    # The same City problem can be reported by three schemas.
    return clean, list(dict.fromkeys(errors))


def _join_rows(rows):
    """Turn rows into bazaars. Returns (bazaars, errors)."""
    bazaars = {}
    errors = []

    def fail(source, messages):
        errors.extend({"row": source, "error": text} for text in messages)

    for source, values in rows:
        clean, messages = _check_row(values)

        if messages:
            fail(source, messages)
            continue

        key = tuple(
            clean[field].casefold()
            for field in ("main_location", "area", "bazaar")
        )
        bazaar = bazaars.get(key)

        if bazaar is None:
            bazaar = bazaars[key] = {
                **{
                    field: clean[field] for field in (
                        "main_location", "area", "bazaar", "address", "city",
                        "opening_days", "layout_type", "market_type"
                    )
                },
                "row": source,
                "stalls": {}
            }
        else:
            for field in ("address", "city", "layout_type", "market_type"):
                old, new = bazaar[field], clean[field]

                if old and new and old.casefold() != new.casefold():
                    fail(source, [
                        f"{COLUMNS[field][0]} is different from "
                        f"{bazaar['row']} for the same bazaar"
                    ])

                bazaar[field] = old or new

            bazaar["opening_days"] = [
                day for day in WEEK_DAYS
                if day in bazaar["opening_days"] or day in clean["opening_days"]
            ]

        for number in clean["stalls"]:
            if number.casefold() in bazaar["stalls"]:
                fail(source, [f"Stall {number} is repeated in this bazaar"])
                continue

            bazaar["stalls"][number.casefold()] = {
                "stall_number": number,
                "category": clean["category"],
                "total_table_count": clean["tables"]
            }

        if len(bazaar["stalls"]) > MAX_STALLS_PER_BAZAAR:
            fail(source, [
                f"A bazaar can have at most {MAX_STALLS_PER_BAZAAR} stalls"
            ])

    return list(bazaars.values()), errors


# ----------------------------------------------------------- add to database

def _same(column, value):
    return func.lower(column) == value.lower()


def import_bazaars(db: Session, content: bytes, extension: str, preview: bool):
    """
    Nothing is saved if any row has an error, or if preview is True.
    Bazaars that already exist are skipped and never changed.
    """
    bazaars, errors = _join_rows(read_rows(content, extension))

    created = {"main_locations": 0, "areas": 0, "bazaars": 0, "stalls": 0}
    skipped = 0
    result = []

    for item in bazaars:
        def fail(message):
            errors.append({"row": item["row"], "error": message})

        city = item["city"].casefold()

        # Main Location
        main_location = db.query(MainLocation).filter(
            _same(MainLocation.name, item["main_location"])
        ).first()

        if main_location is None:
            main_location = MainLocation(
                name=item["main_location"], city=item["city"], is_active=True
            )
            db.add(main_location)
            db.flush()
            created["main_locations"] += 1
        elif main_location.city.strip().casefold() != city:
            fail(
                f"Main Location '{main_location.name}' is in "
                f"{main_location.city}, not {item['city']}"
            )
            continue
        elif not main_location.is_active:
            fail(f"Main Location '{main_location.name}' is inactive")
            continue

        # Area
        area = db.query(Area).filter(
            Area.main_location_id == main_location.id,
            _same(Area.area_name, item["area"])
        ).first()

        if area is None:
            unlinked = db.query(Area).filter(
                Area.main_location_id.is_(None),
                _same(Area.area_name, item["area"]),
                _same(Area.city, item["city"])
            ).first()

            if unlinked:
                fail(
                    f"Area '{unlinked.area_name}' already exists without a "
                    "Main Location. Link it first, then import again"
                )
                continue

            area = Area(
                main_location_id=main_location.id, area_name=item["area"],
                city=item["city"], is_active=True
            )
            db.add(area)
            db.flush()
            created["areas"] += 1
        elif area.city.strip().casefold() != city:
            fail(f"Area '{area.area_name}' is in {area.city}, not {item['city']}")
            continue
        elif not area.is_active:
            fail(f"Area '{area.area_name}' is inactive")
            continue

        # Bazaar
        market = db.query(Location).filter(
            Location.area_id == area.id,
            _same(Location.location_name, item["bazaar"])
        ).first()

        if market is not None:
            status = "already_exists"
            skipped += 1
        else:
            status = "new"
            market = Location(
                area_id=area.id, location_name=item["bazaar"],
                address=item["address"], city=item["city"],
                opening_days=item["opening_days"],
                layout_type=item["layout_type"],
                market_type=item["market_type"],
                is_active=True, is_booking_open=True
            )
            db.add(market)
            db.flush()
            db.add_all(
                Stall(location_id=market.id, is_active=True, **stall)
                for stall in item["stalls"].values()
            )
            db.flush()
            created["bazaars"] += 1
            created["stalls"] += len(item["stalls"])

        result.append({
            "row": item["row"],
            "status": status,
            "main_location": item["main_location"],
            "area": item["area"],
            "bazaar": item["bazaar"],
            "opening_days": item["opening_days"],
            "layout_type": item["layout_type"],
            "stall_count": len(item["stalls"])
        })

    saved = not errors and not preview

    if saved:
        db.commit()
    else:
        db.rollback()

    return {
        "saved": saved,
        "preview": preview,
        "created" if saved else "would_create": created,
        "skipped_existing": skipped,
        "bazaars": result,
        "errors": errors
    }


# ----------------------------------------------------------------- template

def create_template():
    workbook = Workbook()
    sheet = workbook.active
    sheet.title = "Bazaars"
    sheet.append([title for title, _, _ in COLUMNS.values()])

    help_sheet = workbook.create_sheet("Help")
    for row in [
        ["Column", "Required", "How to fill it"],
        ["Main Location", "Yes", "Example: Pune East. Added if it is new"],
        ["Area", "Yes", "Example: Kharadi. Added if it is new"],
        ["Bazaar", "Yes", "Example: Monday Bazaar"],
        ["Address", "Yes", "Example: Near Kharadi Bypass"],
        ["City", "Yes", "Example: Pune"],
        ["Opening Days", "Yes", "Example: Monday, Thursday (or Daily)"],
        ["Shape", "No", "ROW, CURVE or LOOP"],
        ["Market Type", "No", "Example: WEEKLY"],
        ["Stalls", "No", "Example: A1-A13 or A1, A2, B1"],
        ["Category", "No", "What these stalls sell. Example: Vegetables"],
        ["Tables Per Stall", "No", "A number. 1 if left empty"],
        [],
        ["For stalls of another category, repeat the bazaar on a new row."],
    ]:
        help_sheet.append(row)

    for current in (sheet, help_sheet):
        current.freeze_panes = "A2"

        for cell in current[1]:
            cell.font = Font(bold=True, color="FFFFFF")
            cell.fill = PatternFill("solid", fgColor="245AB4")
            current.column_dimensions[cell.column_letter].width = 22

    help_sheet.column_dimensions["C"].width = 60

    output = BytesIO()
    workbook.save(output)
    output.seek(0)
    return output
