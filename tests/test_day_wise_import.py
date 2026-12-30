"""
Day-wise bazaars and Excel import.

Start the server on port 8003 and set MAIN_ADMIN_USERNAME and
MAIN_ADMIN_PASSWORD, then run:
    python -m pytest tests/test_day_wise_import.py -v --tb=line

Creates one "ZZ Import" bazaar and deactivates it at the end.
"""
import os
import time
from io import BytesIO

import pytest
import requests
from openpyxl import Workbook, load_workbook

BASE_URL = "http://127.0.0.1:8003"
TIMEOUT = 30
MONDAY = "2027-01-04"
TUESDAY = "2027-01-05"

HEADINGS = [
    "Main Location", "Area", "Bazaar", "Address", "City",
    "Opening Days", "Shape", "Stalls", "Category"
]


def excel(*rows):
    workbook = Workbook()
    workbook.active.append(HEADINGS)

    for row in rows:
        workbook.active.append(row)

    output = BytesIO()
    workbook.save(output)
    return output.getvalue()


@pytest.fixture(scope="module")
def call():
    username = os.getenv("MAIN_ADMIN_USERNAME")
    password = os.getenv("MAIN_ADMIN_PASSWORD")

    if not username or not password:
        pytest.fail("Set MAIN_ADMIN_USERNAME and MAIN_ADMIN_PASSWORD")

    login = requests.post(
        f"{BASE_URL}/auth/login",
        json={"username": username, "password": password},
        timeout=TIMEOUT
    )
    assert login.status_code == 200, login.text
    headers = {"Authorization": f"Bearer {login.json()['access_token']}"}

    def send(method, path, expect=200, **options):
        response = requests.request(
            method, BASE_URL + path, headers=headers, timeout=TIMEOUT,
            **options
        )
        assert response.status_code == expect, (
            f"{method} {path}: {response.status_code} {response.text[:300]}"
        )
        return response

    return send


def upload(call, content, expect=200, preview=False, name="bazaars.xlsx"):
    return call(
        "POST", "/imports/bazaars", expect,
        params={"preview": preview}, files={"file": (name, content)}
    ).json()


@pytest.fixture(scope="module")
def imported(call):
    main = f"ZZ Import {time.time_ns()}"
    first = [main, "ZZ Area", "ZZ Bazaar", "Test road", "Pune", "Mon", "curve"]
    content = excel(
        [*first, "A1-A3", "Vegetables"],
        [*first, "A10", None]
    )

    preview = upload(call, content, preview=True)
    assert preview["saved"] is False
    names = [m["name"] for m in call("GET", "/main-locations/").json()]
    assert main not in names, "Preview must not save anything"

    result = upload(call, content)
    assert result["saved"] is True
    assert result["created"] == {
        "main_locations": 1, "areas": 1, "bazaars": 1, "stalls": 4
    }

    main_id = next(
        m["id"] for m in call("GET", "/main-locations/").json()
        if m["name"] == main
    )
    page = call("GET", "/day-wise/", params={
        "date": MONDAY, "main_location_id": main_id
    }).json()
    bazaar = page["bazaars"][0]

    yield {
        "row": first, "content": content, "page": page, "bazaar": bazaar,
        "main_id": main_id
    }

    off = {"is_active": False}
    call("PATCH", f"/locations/{bazaar['id']}/status", json=off)
    call("PATCH", f"/areas/{bazaar['area_id']}/status", json=off)
    call("PATCH", f"/main-locations/{main_id}/status", json=off)


def test_day_page_shows_imported_bazaar(imported):
    page = imported["page"]

    assert page["day"] == "Monday"
    assert [d["bazaar_count"] for d in page["days"]] == [1, 0, 0, 0, 0, 0, 0]
    assert page["summary"] == {
        "total_bazaars": 1, "total_stalls": 4,
        "booked_stalls": 0, "free_stalls": 4
    }
    assert [(c["category"], c["total_stalls"]) for c in page["categories"]] \
        == [("Vegetables", 3), ("Not set", 1)]
    assert page["bazaars"][0]["layout_type"] == "CURVE"
    assert [s["stall_number"] for s in page["bazaars"][0]["stalls"]] \
        == ["A1", "A2", "A3", "A10"]


def test_other_day_is_empty(call, imported):
    page = call("GET", "/day-wise/", params={
        "date": TUESDAY, "main_location_id": imported["main_id"]
    }).json()

    assert page["day"] == "Tuesday"
    assert page["bazaars"] == []


def test_shape_can_be_changed(call, imported):
    bazaar = imported["bazaar"]
    body = {
        "location_name": bazaar["location_name"],
        "address": bazaar["address"], "city": bazaar["city"]
    }
    path = f"/locations/{bazaar['id']}"

    changed = call("PUT", path, json={**body, "layout_type": "LOOP"}).json()
    assert changed["layout_type"] == "LOOP"
    call("PUT", path, 422, json={**body, "layout_type": "STAR"})


def test_importing_again_adds_nothing(call, imported):
    result = upload(call, imported["content"])

    assert result["skipped_existing"] == 1
    assert not any(result["created"].values())


def test_one_bad_row_saves_nothing(call, imported):
    good = [*imported["row"], "B1", None]
    good[2] = "ZZ Should Not Be Saved"
    bad = [*good]
    bad[2], bad[5] = "ZZ Bad", "Funday"

    result = upload(call, excel(good, bad), expect=422)

    assert result["saved"] is False
    assert "Funday" in result["errors"][0]["error"]

    names = [m["location_name"] for m in call("GET", "/locations/").json()]
    assert "ZZ Should Not Be Saved" not in names


def test_unusable_files_are_rejected(call):
    upload(call, b"hello", expect=400, name="notes.txt")
    upload(call, b"hello", expect=400)
    upload(call, b"hello", expect=400, name="broken.pdf")


def test_template_downloads(call):
    content = call("GET", "/imports/bazaars/template").content
    sheet = load_workbook(BytesIO(content)).worksheets[0]

    assert sheet["A1"].value == "Main Location"
