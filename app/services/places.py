"""
Connects the app's place text with Main Locations and Areas.

The app has one text for a place, such as "Shivajinagar, PMC":
    PMC           -> Main Location
    Shivajinagar  -> Area
"""
import re

from fastapi import HTTPException
from sqlalchemy.orm import Session

from app.models import Area, MainLocation

# The app uses the same text (lib/core/places.dart).
NO_LOCATION = "Location not set"

# Bazaars for which no corporation was chosen in the app.
OTHER = "Other"

# name: (city, other names, known locations). Same list as in the app.
CORPORATIONS = {
    "PMC": ("Pune", [
        "Pune", "Pune City", "Pune Municipal Corporation"
    ], [
        "Aundh", "Balewadi", "Baner", "Bavdhan", "Bibwewadi", "Camp",
        "Dhankawadi", "Dhanori", "Hadapsar", "Kalyani Nagar", "Karve Nagar",
        "Katraj", "Keshav Nagar", "Kharadi", "Kondhwa", "Koregaon Park",
        "Kothrud", "Lohegaon", "Magarpatta", "Mahalunge", "Manjari",
        "Mundhwa", "Narhe", "Pashan", "Pisoli", "Shivajinagar",
        "Sinhagad Road", "Sus", "Swargate", "Undri", "Viman Nagar",
        "Vishrantwadi", "Wadgaon Sheri", "Wagholi", "Wanowrie", "Warje",
        "Yerawada",
    ]),
    "PCMC": ("Pimpri Chinchwad", [
        "Pimpri Chinchwad", "Pimpri-Chinchwad Municipal Corporation"
    ], [
        "Akurdi", "Bhosari", "Charholi", "Chikhali", "Chinchwad", "Dighi",
        "Kalewadi", "Kasarwadi", "Kiwale", "Mamurdi", "Moshi", "Nigdi",
        "Pimpri", "Pimple Gurav", "Pimple Nilakh", "Pimple Saudagar",
        "Punawale", "Rahatani", "Ravet", "Sangvi", "Tathawade", "Thergaon",
        "Wakad",
    ]),
    "PMRDA": ("Pune", [], [
        "Fursungi", "Hinjewadi", "Kesnand", "Lonikand", "Maan", "Marunji",
    ]),
}


def place_key(text: str) -> str:
    """"Shivaji Nagar", "shivajinagar" and "Shivaji-nagar" are the same."""
    return re.sub(r"[\s,.\-_/]+", "", text or "").lower()


def find_corporation(text: str) -> str | None:
    key = place_key(text)

    for name, (_, other_names, _) in CORPORATIONS.items():
        if key and key in [place_key(n) for n in (name, *other_names)]:
            return name

    return None


def known_location(text: str) -> tuple[str, str] | None:
    """(corporation, location) of a well-known location."""
    key = place_key(text)

    for name, (_, _, locations) in CORPORATIONS.items():
        for location in locations:
            if key and place_key(location) == key:
                return name, location

    return None


def split_place(text: str) -> tuple[str, str]:
    """"Aundh, PMC" -> ("PMC", "Aundh"). A part that is not known is empty."""
    text = (text or "").strip()

    if "," in text:
        location, tail = (part.strip() for part in text.rsplit(",", 1))
        return find_corporation(tail) or tail, location

    corporation = find_corporation(text)

    if corporation:
        return corporation, ""

    return known_location(text) or ("", text)


def join_place(corporation: str, location: str) -> str:
    # A comma inside a name would be read as the separator.
    corporation = corporation.replace(",", " ").strip()
    location = location.replace(",", " ").strip()

    if not corporation or place_key(corporation) == place_key(OTHER):
        return location

    return f"{location}, {corporation}" if location else corporation


def place_text(market, area, main_location) -> str:
    """The place of a saved bazaar, as the app shows it."""
    if area is None:
        return market.city

    return join_place(
        main_location.name if main_location else area.city, area.area_name
    )


def same_place(first: str, second: str) -> bool:
    return [place_key(part) for part in split_place(first)] == [
        place_key(part) for part in split_place(second)
    ]


def _find_main_location(db: Session, corporation: str):
    items = db.query(MainLocation).order_by(MainLocation.id).all()
    key = place_key(corporation)

    for item in items:
        if place_key(item.name) == key:
            return item

    # A Main Location named "Pune" is PMC in the app.
    for item in items:
        if place_key(find_corporation(item.name) or "") == key:
            return item

    return None


def get_or_create_area(db: Session, text: str) -> Area:
    """
    The Area for a place text. A new Main Location or Area is added when it
    does not exist yet. The caller commits.
    """
    corporation, location = split_place(text)

    if len(location) < 2 or text.strip() == NO_LOCATION:
        raise HTTPException(
            400, "Choose the corporation and location of this bazaar"
        )

    corporation = corporation or OTHER
    main_location = _find_main_location(db, corporation)

    if main_location is None:
        city = CORPORATIONS.get(corporation, (corporation,))[0]
        main_location = MainLocation(
            name=corporation[:150],
            city=city[:100] if len(city) > 1 else OTHER,
            is_active=True
        )
        db.add(main_location)
        db.flush()

    if not main_location.is_active:
        raise HTTPException(
            400, f"Main Location '{main_location.name}' is inactive"
        )

    def find(main_location_id):
        areas = db.query(Area).filter(
            Area.main_location_id == main_location_id
            if main_location_id else Area.main_location_id.is_(None)
        ).order_by(Area.id)

        for area in areas:
            if place_key(area.area_name) == place_key(location):
                return area

        return None

    area = find(main_location.id)

    if area is None:
        # An older Area without a Main Location is linked now.
        unlinked = find(None)

        if unlinked and place_key(unlinked.city) == place_key(
                main_location.city):
            area = unlinked
            area.main_location_id = main_location.id
        else:
            area = Area(
                main_location_id=main_location.id,
                area_name=location[:150],
                city=main_location.city,
                is_active=True
            )
            db.add(area)

        db.flush()

    if not area.is_active:
        raise HTTPException(400, f"Area '{area.area_name}' is inactive")

    return area
