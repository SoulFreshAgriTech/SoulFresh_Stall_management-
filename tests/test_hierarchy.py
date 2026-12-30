"""
Main Location -> Area -> Market rules.

Start the server on port 8003 and set MAIN_ADMIN_USERNAME and
MAIN_ADMIN_PASSWORD, then run:  pytest tests/test_hierarchy.py -v

Creates a few "ZZ Test" records and deactivates them at the end.
"""
import os
import time

import pytest
import requests

BASE_URL = "http://127.0.0.1:8003"
TIMEOUT = 15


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

    def send(method, path, body=None, expect=200):
        response = requests.request(
            method, BASE_URL + path, json=body, headers=headers,
            timeout=TIMEOUT
        )
        assert response.status_code == expect, (
            f"{method} {path}: {response.status_code} {response.text}"
        )
        return response.json()

    return send


@pytest.fixture(scope="module")
def data(call):
    unique = time.time_ns()

    main = call("POST", "/main-locations/", {
        "name": f"ZZ Test Main {unique}", "city": "Pune"
    }, 201)
    area = call("POST", "/areas/", {
        "main_location_id": main["id"],
        "area_name": "ZZ Test Area", "city": "Pune"
    }, 201)
    market = call("POST", "/locations/", {
        "area_id": area["id"], "location_name": f"ZZ Test Market {unique}",
        "address": "Kharadi", "city": "Pune", "opening_days": ["Monday"]
    }, 201)

    yield {"main": main, "area": area, "market": market}

    call("PATCH", f"/locations/{market['id']}/status", {"is_active": False})
    call("PATCH", f"/areas/{area['id']}/status", {"is_active": False})
    call("PATCH", f"/main-locations/{main['id']}/status", {"is_active": False})


def test_hierarchy_is_linked(call, data):
    areas = call("GET", f"/main-locations/{data['main']['id']}/areas")
    markets = call("GET", f"/locations/area/{data['area']['id']}")

    assert [a["id"] for a in areas] == [data["area"]["id"]]
    assert [m["id"] for m in markets] == [data["market"]["id"]]


def test_main_location_bad_input(call, data):
    main = data["main"]
    path = f"/main-locations/{main['id']}"

    call("POST", "/main-locations/", {"name": main["name"], "city": "Pune"}, 409)
    call("POST", "/main-locations/", {"name": "    ", "city": "Pune"}, 422)
    call("PUT", path, {"name": None}, 422)
    call("PUT", path, {"city": "Mumbai"}, 400)

    # Saving again with its own name is allowed.
    call("PUT", path, {"name": main["name"], "description": "Updated"})


def test_area_bad_input(call, data):
    main_id = data["main"]["id"]
    path = f"/areas/{data['area']['id']}"

    call("POST", "/areas/", {"main_location_id": main_id,
         "area_name": "zz test area", "city": "Pune"}, 409)
    call("POST", "/areas/", {"main_location_id": main_id,
         "area_name": "ZZ Other", "city": "Mumbai"}, 400)
    call("PUT", path, {"area_name": None}, 422)
    call("PUT", path, {"city": "Nashik"}, 400)
    call("PUT", path, {"main_location_id": None}, 400)
    call("PUT", path, {"area_name": "ZZ Test Area", "city": "Pune",
         "main_location_id": main_id, "description": "Updated"})


def test_invalid_opening_day(call, data):
    call("POST", "/locations/", {
        "area_id": data["area"]["id"], "location_name": "ZZ Bad Day",
        "address": "Kharadi", "city": "Pune", "opening_days": ["Funday"]
    }, 400)


def test_market_is_listed_on_its_day(call, data):
    def ids(day):
        return [m["id"] for m in call("GET", f"/locations/day/{day}")["markets"]]

    assert data["market"]["id"] in ids("Monday")
    assert data["market"]["id"] not in ids("Tuesday")


def test_inactive_main_location_blocks_bookings(call, data):
    main_path = f"/main-locations/{data['main']['id']}/status"
    market_path = f"/locations/{data['market']['id']}"

    call("PATCH", main_path, {"is_active": False})

    try:
        assert call("GET", market_path)["is_booking_open"] is False
        call("PATCH", f"{market_path}/booking-status",
             {"is_booking_open": True}, 400)
        call("POST", "/locations/", {
            "area_id": data["area"]["id"], "location_name": "ZZ Blocked",
            "address": "Kharadi", "city": "Pune"
        }, 400)
    finally:
        call("PATCH", main_path, {"is_active": True})

    reopened = call("PATCH", f"{market_path}/booking-status",
                    {"is_booking_open": True})
    assert reopened["is_booking_open"] is True
