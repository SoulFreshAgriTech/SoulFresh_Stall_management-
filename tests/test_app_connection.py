"""
The requests that the Flutter app sends, with the fields that it reads.

Start the server on port 8003 and set MAIN_ADMIN_USERNAME and
MAIN_ADMIN_PASSWORD, then run:
    python -m pytest tests/test_app_connection.py -v --tb=line

Adds a few "ZZ App" records and deactivates them at the end.
"""
import time
from io import BytesIO

import pytest
import requests
from openpyxl import Workbook

from tests.helpers import BASE_URL, TIMEOUT, admin_login

UNIQUE = str(time.time_ns())
MAIN = f"ZZ App {UNIQUE}"
PLACE = f"ZZ Spot, {MAIN}"


@pytest.fixture(scope="module")
def call():
    headers = admin_login()

    def send(method, path, expect=200, **options):
        response = requests.request(
            method, BASE_URL + path, headers=headers, timeout=TIMEOUT,
            **options
        )
        assert response.status_code == expect, (
            f"{method} {path}: {response.status_code} {response.text[:300]}"
        )
        return response.json()

    yield send

    off = {"is_active": False}

    for bazaar in send("GET", "/areas/bazaars"):
        if UNIQUE in bazaar["location_name"] and bazaar["is_active"]:
            send("PATCH", f"/locations/{bazaar['id']}/status", json=off)

    for main in send("GET", "/main-locations/"):
        if UNIQUE in main["name"]:
            for area in send("GET", f"/main-locations/{main['id']}/areas"):
                send("PATCH", f"/areas/{area['id']}/status", json=off)
            send("PATCH", f"/main-locations/{main['id']}/status", json=off)


def form(name, city=PLACE, **changes):
    """What the Add bazaar form sends."""
    return {
        "location_name": f"{name} {UNIQUE}", "city": city,
        "address": "Test road", "market_type": None,
        "opening_days": ["MONDAY", "THURSDAY"],
        "caretakers": {"MONDAY": "Vinod"},
        "planned_opening_date": None, "actual_opening_date": None,
        **changes
    }


def listed(call, bazaar_id, **query):
    return next(
        b for b in call("GET", "/areas/bazaars", params=query)
        if b["id"] == bazaar_id
    )


@pytest.fixture(scope="module")
def bazaar_id(call):
    return call("POST", "/locations/", 201, json=form("ZZ App One"))["id"]


def stall(number, x, **more):
    return {
        "stall_number": number, "total_table_count": 2, "pos_x": x,
        "pos_y": 40.0, "width": 50.0, "height": 40.0, "rotation": 15.0, **more
    }


def save(call, bazaar_id, stalls, removed=(), expect=200, items=()):
    return call("PUT", f"/locations/{bazaar_id}/layout", expect, json={
        "layout_width": 600, "layout_height": 400,
        "layout_items": list(items), "stalls": stalls,
        "removed_stall_ids": list(removed)
    })


def test_place_becomes_main_location_and_area(call, bazaar_id):
    bazaar = listed(call, bazaar_id, date="2027-01-04")

    assert bazaar["city"] == PLACE
    assert bazaar["area_id"] and bazaar["main_location_id"]
    assert bazaar["opening_days"] == ["MONDAY", "THURSDAY"]
    assert bazaar["caretakers"] == {"MONDAY": "Vinod"}
    assert bazaar["has_layout"] is False
    assert [bazaar[k] for k in (
        "total_stalls", "booked_stalls", "free_stalls"
    )] == [0, 0, 0]


def test_editing_keeps_the_place_or_moves_it(call, bazaar_id):
    path = f"/locations/{bazaar_id}"
    before = listed(call, bazaar_id)

    call("PUT", path, json=form("ZZ App One", caretakers={"THURSDAY": "Anil"}))
    same = listed(call, bazaar_id)
    assert same["area_id"] == before["area_id"]
    assert same["caretakers"] == {"THURSDAY": "Anil"}

    call("PUT", path, json=form("ZZ App One", f"ZZ Other Spot, {MAIN}"))
    moved = listed(call, bazaar_id)
    assert moved["city"] == f"ZZ Other Spot, {MAIN}"
    assert moved["main_location_id"] == before["main_location_id"]

    call("PUT", path, json=form("ZZ App One"))
    assert listed(call, bazaar_id)["area_id"] == before["area_id"]


def test_a_place_needs_a_location(call):
    call("POST", "/locations/", 400, json=form("ZZ App Bad", "PMC"))


def test_stall_map(call, bazaar_id):
    road = {
        "type": "lane", "label": "Road", "x": 40.0, "y": 90.0, "w": 100.0,
        "h": 40.0, "rotation": 0.0, "points": [[40.0, 90.0], [140.5, 95.0]]
    }
    save(call, bazaar_id, [stall("A1", 40.0), stall("A2", 100.5)],
         items=[road])

    path = f"/locations/{bazaar_id}/layout"
    layout = call("GET", path, params={"date": "2027-01-04"})
    a1, a2 = layout["stalls"]

    assert layout["location_id"] == bazaar_id
    assert layout["layout_items"] == [road]
    assert (a2["stall_number"], a2["pos_x"], a2["rotation"]) \
        == ("A2", 100.5, 15)
    assert a1["is_active"] is True and a1["booking"] is None
    assert listed(call, bazaar_id)["has_layout"] is True

    # Swap two numbers, add a stall and remove none
    save(call, bazaar_id, [
        stall("A2", 40.0, id=a1["id"]), stall("A1", 100.0, id=a2["id"]),
        stall("A10", 160.0)
    ])
    numbers = {s["id"]: s["stall_number"] for s in call("GET", path)["stalls"]}
    assert numbers[a1["id"]] == "A2" and numbers[a2["id"]] == "A1"

    # Remove one and use its number again
    after = save(
        call, bazaar_id, [stall("A1", 100.0, id=a2["id"]), stall("A2", 1.0)],
        removed=[a1["id"]] + [
            i for i, number in numbers.items() if number == "A10"
        ]
    )
    assert [s["stall_number"] for s in after["stalls"]] == ["A1", "A2"]

    save(call, bazaar_id, [stall("B1", 1.0), stall("b1", 60.0)], expect=400)
    save(call, bazaar_id, [stall("A2", 1.0)], expect=409)
    save(call, 0, [], expect=404)


def test_excel_import(call):
    workbook = Workbook()

    for row in [
        ["Bazaar list 2027"], [], ["SUNDAY"], ["Sr No", "Bazaar", "Caretaker"],
        [1, f"ZZ App Two {UNIQUE}", "Sujit"], ["MONDAY"],
        [1, f"ZZ App Two {UNIQUE}", "Nana"],
        [2, f"ZZ App One {UNIQUE}", "Vinod"]
    ]:
        workbook.active.append(row)

    table = workbook.create_sheet("Table")
    table.append(["Bazaar", "Day", "Caretaker", "Location", "Address"])
    table.append([
        f"ZZ App Three {UNIQUE}", "Sun, Wed", "Asha", PLACE, "Near gate"
    ])
    table.append([f"ZZ App Four {UNIQUE}", "Funday", "", PLACE, ""])
    content = BytesIO()
    workbook.save(content)

    def preview():
        data = call("POST", "/locations/import/preview", files={
            "file": ("list.xlsx", content.getvalue())
        })
        return data, {i["name"].split()[2]: i for i in data["items"]}

    data, found = preview()

    assert data["rows_read"] == 5
    assert len(data["problems"]) == 1 and "Funday" in data["problems"][0]
    assert found["Two"]["opening_days"] == ["MONDAY", "SUNDAY"]
    assert found["Two"]["caretakers"] == {"SUNDAY": "Sujit", "MONDAY": "Nana"}
    assert (found["Two"]["status"], found["Two"]["city"]) == ("NEW", "")
    assert found["One"]["status"] == "SAME"
    assert found["One"]["location_source"] == "existing"
    assert found["Three"]["city"] == PLACE
    assert found["Three"]["opening_days"] == ["WEDNESDAY", "SUNDAY"]

    fields = ("existing_id", "name", "city", "address", "opening_days",
              "caretakers")
    items = [
        {field: found[key][field] for field in fields}
        for key in ("Two", "Three")
    ]
    assert call("POST", "/locations/import", json={"items": items}) \
        == {"added": 2, "updated": 0}

    # The same file again finds them, and adds nothing twice
    _, again = preview()
    assert again["Two"]["status"] == again["Three"]["status"] == "SAME"

    # A bazaar without a location can still be edited, and placed later
    path = f"/locations/{again['Two']['existing_id']}"
    call("PUT", path, json=form("ZZ App Two", "Location not set"))
    call("PUT", path, json=form("ZZ App Two"))
    assert listed(call, again["Two"]["existing_id"])["city"] == PLACE


def test_wrong_import_file(call):
    call("POST", "/locations/import/preview", 400,
         files={"file": ("notes.txt", b"hello")})
