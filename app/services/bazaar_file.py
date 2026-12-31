"""
Finds bazaars in an Excel or PDF file for the app's import screen.

It reads a list below each day
    SUNDAY
    1 | Kamla Nehru | Sujit Gade
or a table with headings
    Bazaar | Day | Caretaker | Location | Address

Nothing is saved here.
"""
import re
from io import BytesIO

import pdfplumber
from openpyxl import load_workbook
from sqlalchemy.orm import Session

from app.models import Area, Location, MainLocation
from app.routes.locations import WEEK_DAYS, market_runs_on_day
from app.services.bazaar_import import ImportFileError, _text
from app.services.places import (
    NO_LOCATION,
    find_corporation,
    join_place,
    known_location,
    place_key,
    place_text,
    same_place,
    split_place
)


MAX_ROWS = 3000
MAX_PAGES = 100
DAYS = [day.upper() for day in WEEK_DAYS]

_DAY_WORDS = {
    word: day
    for day, words in zip(DAYS, [
        "monday mon somvar सोमवार",
        "tuesday tue tues mangalvar मंगळवार मंगलवार",
        "wednesday wed weds budhvar बुधवार",
        "thursday thu thur thurs guruvar गुरुवार गुरूवार",
        "friday fri shukravar शुक्रवार",
        "saturday sat shanivar शनिवार",
        "sunday sun ravivar रविवार",
    ])
    for word in words.split()
}
_ALL_DAYS = {"daily", "all", "all days", "every day", "everyday", "दररोज"}

_HEADINGS = {
    heading: field
    for field, headings in {
        "name": [
            "bazaar", "bazar", "bazaar name", "bazar name", "market",
            "market name", "society", "society name", "name", "बाजार"
        ],
        "days": [
            "day", "days", "opening day", "opening days", "bazaar day",
            "market day", "वार"
        ],
        "caretaker": [
            "caretaker", "caretaker name", "care taker", "supervisor",
            "incharge", "in charge"
        ],
        "location": ["location", "area", "area name", "place"],
        "corporation": ["corporation", "main location"],
        "address": ["address", "bazaar address", "market address"],
        "number": ["no", "sr", "sr no", "s no", "sl no", "number"],
    }.items()
    for heading in headings
}


def _plain(text):
    return re.sub(r"[\s.:()\-_*]+", " ", text).strip().casefold()


def read_days(text):
    """"Sun, Wed" -> ["WEDNESDAY", "SUNDAY"]. None if a word is not a day."""
    if _plain(text) in _ALL_DAYS:
        return list(DAYS)

    words = [
        word for word in re.split(r"[\s,;/&+.]+|\band\b", text.casefold())
        if word
    ]
    found = {_DAY_WORDS.get(word) for word in words}

    if not words or None in found:
        return None

    return [day for day in DAYS if day in found]


def _title_day(cells):
    """The day of a title row such as "SUNDAY" or "Sunday Bazaar"."""
    filled = {cell for cell in cells if cell}

    if len(filled) != 1:
        return None

    text = re.sub(
        r"\b(bazaars?|bazars?|markets?|list)\b", " ", filled.pop().casefold()
    )
    days = read_days(text.strip(" :-()"))
    return days[0] if days and len(days) == 1 else None


# ------------------------------------------------------------ read the file

def _excel_rows(content):
    try:
        workbook = load_workbook(
            BytesIO(content), read_only=True, data_only=True
        )
    except Exception:
        raise ImportFileError("This Excel file could not be opened")

    try:
        for sheet in workbook.worksheets:
            yield None

            for number, row in enumerate(
                    sheet.iter_rows(values_only=True), start=1):
                yield (
                    f"{sheet.title}, row {number}",
                    [_text(value) for value in row],
                    True
                )
    finally:
        workbook.close()


def _line_cells(words):
    """Splits one line of PDF text where the gap between words is wide."""
    cells = []
    end = None

    for word in words:
        gap = 0.9 * (word["bottom"] - word["top"])

        if end is not None and word["x0"] - end <= gap:
            cells[-1] += " " + word["text"]
        else:
            cells.append(word["text"])

        end = word["x1"]

    return cells


def _pdf_rows(content):
    try:
        pdf = pdfplumber.open(BytesIO(content))
    except Exception:
        raise ImportFileError("This PDF file could not be opened")

    with pdf:
        if len(pdf.pages) > MAX_PAGES:
            raise ImportFileError(f"The PDF has more than {MAX_PAGES} pages")

        any_text = False

        for page_number, page in enumerate(pdf.pages, start=1):
            source = f"Page {page_number}"
            tables = page.find_tables()
            parts = [(table.bbox[1], table.extract()) for table in tables]
            lines = {}

            for word in page.extract_words():
                any_text = True
                middle = (word["top"] + word["bottom"]) / 2

                if any(
                    t.bbox[0] <= word["x0"] <= t.bbox[2]
                    and t.bbox[1] <= middle <= t.bbox[3]
                    for t in tables
                ):
                    continue

                top = next(
                    (key for key in lines if abs(key - middle) < 4), middle
                )
                lines.setdefault(top, []).append(word)

            for top, words in lines.items():
                words.sort(key=lambda word: word["x0"])
                parts.append((top, _line_cells(words)))

            for _, part in sorted(parts, key=lambda item: item[0]):
                if part and isinstance(part[0], list):
                    for row in part:
                        yield source, [_text(value) for value in row], True
                else:
                    yield source, part, False

        if not any_text:
            raise ImportFileError(
                "This PDF has no text. Scanned or photographed PDFs cannot "
                "be read; use an Excel file instead."
            )


def _headings(cells):
    fields = {}

    for position, cell in enumerate(cells):
        field = _HEADINGS.get(_plain(cell))

        if field and field not in fields.values():
            fields[position] = field

    names = set(fields.values())
    # "Name" alone is no table; another known heading must be next to it.
    return fields if "name" in names and len(names) > 1 else None


def read_file(content):
    """Returns (entries, number of rows, problems)."""
    if content.startswith(b"%PDF"):
        rows = _pdf_rows(content)
    elif content.startswith(b"PK"):
        rows = _excel_rows(content)
    else:
        raise ImportFileError("Choose an Excel (.xlsx) or PDF file")

    entries, problems = [], []
    day = headings = None
    count = 0

    for row in rows:
        if row is None:
            # Another sheet
            day = headings = None
            continue

        source, cells, in_table = row

        if not any(cells):
            continue

        title_day = _title_day(cells)

        if title_day:
            day = title_day

            if headings and "days" in headings.values():
                headings = None
            continue

        new_headings = _headings(cells)

        if new_headings:
            headings = new_headings
            continue

        entry = {}

        if headings and in_table:
            entry = {
                field: cells[position]
                for position, field in headings.items()
                if position < len(cells)
            }
        elif day:
            numbered = re.match(r"^\d{1,4}\s*[.)]?(?:\s+|$)", cells[0])
            filled = [cell for cell in cells if cell]

            if numbered:
                rest = cells[0][numbered.end():].strip()
                filled = ([rest] if rest else []) + [
                    cell for cell in cells[1:] if cell
                ]
            elif not in_table:
                # Text between the lists, such as a page title
                continue

            if filled:
                entry = {
                    "name": filled[0],
                    "caretaker": filled[1] if len(filled) > 1 else ""
                }

        name = entry.get("name", "")

        if not name:
            continue

        count += 1

        if count > MAX_ROWS:
            raise ImportFileError(
                f"The file has more than {MAX_ROWS} rows. Please split it."
            )

        if not 2 <= len(name) <= 150:
            problems.append(f"{source}: '{name[:40]}' is not a bazaar name")
            continue

        days_text = entry.get("days", "")
        days = read_days(days_text) if days_text else ([day] if day else [])

        if days is None:
            problems.append(f"{source}: '{days_text}' is not a day ({name})")
            days = []

        entries.append({
            "name": name,
            "days": days,
            "caretaker": entry.get("caretaker", "")[:100],
            "location": entry.get("location", ""),
            "corporation": entry.get("corporation", ""),
            "address": entry.get("address", "")[:255]
        })

    if not entries:
        raise ImportFileError(
            "No bazaars were found. Use a list below each day, or a table "
            "with the headings Bazaar, Day, Caretaker and Location."
        )

    return entries, count, problems


# ---------------------------------------------- compare with the database

class SavedBazaars:
    def __init__(self, db: Session):
        self.by_name = {}
        self.areas = {}

        for market, area, main in (
            db.query(Location, Area, MainLocation)
            .outerjoin(Area, Location.area_id == Area.id)
            .outerjoin(MainLocation, Area.main_location_id == MainLocation.id)
            .order_by(Location.id)
        ):
            self.by_name.setdefault(place_key(market.location_name), []) \
                .append((market, place_text(market, area, main)))

        for area, main in db.query(Area, MainLocation).join(
                MainLocation, Area.main_location_id == MainLocation.id):
            self.areas.setdefault(place_key(area.area_name), []).append(
                join_place(main.name, area.area_name)
            )

    def find(self, name, city):
        """(bazaar, its place) or None. Without a city, only a clear match."""
        found = self.by_name.get(place_key(name), [])

        if city:
            same = [item for item in found if same_place(item[1], city)]
            open_place = [item for item in found if item[1] == NO_LOCATION]
            return (same or open_place or [None])[0]

        return found[0] if len(found) == 1 else None

    def place_named(self, text):
        """The place for a location name, or an empty text."""
        saved = self.areas.get(place_key(text), [])

        if len(saved) == 1:
            return saved[0]

        known = known_location(text)
        return join_place(*known) if known else ""


def _find_place(entry, saved):
    """(place, source) of one row."""
    location, corporation = entry["location"], entry["corporation"]

    if corporation and location:
        return join_place(
            find_corporation(corporation) or corporation, location
        ), "file"

    if location:
        found, spot = split_place(location)

        if not spot:
            return "", ""
        if "," in location:
            return join_place(found, spot), "file"

        return saved.place_named(spot) or join_place(found, spot), "file"

    same_name = saved.place_named(entry["name"])

    if same_name:
        return same_name, "name"

    # "Kumar Society Baner" is probably in Baner. The app asks to check it.
    words = entry["name"].split()

    for size in (2, 1):
        for start in range(len(words) - size + 1):
            text = " ".join(words[start:start + size])
            place = saved.place_named(text) if len(text) > 3 else ""

            if place:
                return place, "project"

    return "", ""


def _merge(entries, saved):
    items = {}

    for entry in entries:
        city, source = _find_place(entry, saved)
        key = (place_key(entry["name"]), place_key(city))
        item = items.setdefault(key, {
            "name": entry["name"], "city": city, "location_source": source,
            "address": "", "opening_days": [], "caretakers": {}, "notes": []
        })
        item["address"] = item["address"] or entry["address"]
        item["opening_days"] = [
            day for day in DAYS
            if day in item["opening_days"] or day in entry["days"]
        ]

        for day in entry["days"]:
            old, new = item["caretakers"].get(day), entry["caretaker"]

            if new and old and place_key(old) != place_key(new):
                item["notes"].append(
                    f"Two caretakers for {day.title()}: {old} and {new}"
                )
            elif new:
                item["caretakers"][day] = new

    return list(items.values())


def preview_file(db: Session, content: bytes):
    entries, count, problems = read_file(content)
    saved = SavedBazaars(db)
    items = _merge(entries, saved)

    for item in items:
        match = saved.find(
            item["name"],
            # A guessed place must not hide a bazaar that is already saved.
            item["city"] if item["location_source"] == "file" else ""
        )
        item["existing_id"] = None
        item["status"] = "NEW"

        if match:
            market, city = match
            fills_place = city == NO_LOCATION and bool(item["city"])
            new_days = any(
                not market_runs_on_day(market.opening_days, day.title())
                for day in item["opening_days"]
            )
            new_people = any(
                (market.caretakers or {}).get(day) != person
                for day, person in item["caretakers"].items()
            )
            item["existing_id"] = market.id
            item["status"] = (
                "UPDATE" if new_days or new_people or fills_place else "SAME"
            )

            if not fills_place:
                item["name"] = market.location_name
                item["city"] = "" if city == NO_LOCATION else city
                item["location_source"] = "existing"
        elif len(saved.by_name.get(place_key(item["name"]), [])) > 1:
            item["notes"].append("Several saved bazaars have this name")

        if not item["opening_days"]:
            item["notes"].append("No day found")

    if len(problems) > 20:
        problems = problems[:20] + [f"and {len(problems) - 20} more"]

    return {"rows_read": count, "problems": problems, "items": items}
