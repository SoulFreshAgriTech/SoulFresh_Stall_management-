
import os
import time
import pytest
import requests

BASE_URL = "http://127.0.0.1:8003"
TIMEOUT = 15

ADMIN_USERNAME = os.getenv("MAIN_ADMIN_USERNAME")
ADMIN_PASSWORD = os.getenv("MAIN_ADMIN_PASSWORD")


@pytest.fixture(scope="module")
def admin_headers():
    assert ADMIN_USERNAME, "MAIN_ADMIN_USERNAME missing"
    assert ADMIN_PASSWORD, "MAIN_ADMIN_PASSWORD missing"

    response = requests.post(
        f"{BASE_URL}/auth/login",
        json={
            "username": ADMIN_USERNAME,
            "password": ADMIN_PASSWORD
        },
        timeout=TIMEOUT
    )

    assert response.status_code == 200, response.text

    token = response.json()["access_token"]

    return {"Authorization": f"Bearer {token}"}


@pytest.fixture(scope="module")
def test_location(admin_headers):
    unique = str(int(time.time()))

    main_location = requests.post(
        f"{BASE_URL}/main-locations/",
        json={"name": f"API Test Main {unique}", "city": "Pune"},
        headers=admin_headers,
        timeout=TIMEOUT
    )
    assert main_location.status_code == 201, main_location.text

    area = requests.post(
        f"{BASE_URL}/areas/",
        json={
            "main_location_id": main_location.json()["id"],
            "area_name": f"API Test Area {unique}",
            "city": "Pune"
        },
        headers=admin_headers,
        timeout=TIMEOUT
    )
    assert area.status_code == 201, area.text

    payload = {
        "area_id": area.json()["id"],
        "location_name": f"API Test Market {unique}",
        "address": "Kharadi Pune",
        "city": "Pune",
        "market_type": "WEEKLY",
        "opening_days": ["MONDAY", "THURSDAY"],
        "planned_opening_date": "2027-01-05",
        "actual_opening_date": None
    }

    response = requests.post(
        f"{BASE_URL}/locations/",
        json=payload,
        headers=admin_headers,
        timeout=TIMEOUT
    )

    assert response.status_code == 201, response.text

    return response.json()


@pytest.fixture(scope="module")
def test_stall(admin_headers, test_location):
    unique = str(int(time.time()))

    payload = {
        "location_id": test_location["id"],
        "stall_number": f"TEST-{unique}",
        "stall_size": "10x10",
        "category": "Vegetables",
        "total_table_count": 5
    }

    response = requests.post(
        f"{BASE_URL}/stalls/",
        json=payload,
        headers=admin_headers,
        timeout=TIMEOUT
    )

    assert response.status_code == 201, response.text

    return response.json()


# ---------------- LOCATION TESTS ----------------

def test_get_all_locations(admin_headers, test_location):
    response = requests.get(
        f"{BASE_URL}/locations/",
        headers=admin_headers,
        timeout=TIMEOUT
    )

    assert response.status_code == 200
    assert isinstance(response.json(), list)

    ids = [item["id"] for item in response.json()]
    assert test_location["id"] in ids

    print("PASS: Get all locations")


def test_get_single_location(admin_headers, test_location):
    response = requests.get(
        f"{BASE_URL}/locations/{test_location['id']}",
        headers=admin_headers,
        timeout=TIMEOUT
    )

    assert response.status_code == 200
    assert response.json()["id"] == test_location["id"]

    print("PASS: Get single location")


def test_update_location_preserves_schedule(admin_headers, test_location):
    payload = {
        "location_name": test_location["location_name"] + " Updated",
        "address": "Updated Kharadi Pune",
        "city": "Pune"
    }

    response = requests.put(
        f"{BASE_URL}/locations/{test_location['id']}",
        json=payload,
        headers=admin_headers,
        timeout=TIMEOUT
    )

    assert response.status_code == 200, response.text

    data = response.json()

    assert data["location_name"] == payload["location_name"]
    assert data["opening_days"] == ["MONDAY", "THURSDAY"]
    assert data["planned_opening_date"] == "2027-01-05"

    print("PASS: Location update preserves omitted schedule fields")


def test_close_and_open_location_bookings(admin_headers, test_location):
    location_id = test_location["id"]

    close_response = requests.patch(
        f"{BASE_URL}/locations/{location_id}/booking-status",
        json={"is_booking_open": False},
        headers=admin_headers,
        timeout=TIMEOUT
    )

    assert close_response.status_code == 200
    assert close_response.json()["is_booking_open"] is False

    open_response = requests.patch(
        f"{BASE_URL}/locations/{location_id}/booking-status",
        json={"is_booking_open": True},
        headers=admin_headers,
        timeout=TIMEOUT
    )

    assert open_response.status_code == 200
    assert open_response.json()["is_booking_open"] is True

    print("PASS: Close and open location bookings")


def test_inactive_location_closes_bookings(admin_headers, test_location):
    location_id = test_location["id"]

    response = requests.patch(
        f"{BASE_URL}/locations/{location_id}/status",
        json={"is_active": False},
        headers=admin_headers,
        timeout=TIMEOUT
    )

    assert response.status_code == 200
    assert response.json()["is_active"] is False
    assert response.json()["is_booking_open"] is False

    # Restore location for remaining tests
    restore = requests.patch(
        f"{BASE_URL}/locations/{location_id}/status",
        json={"is_active": True},
        headers=admin_headers,
        timeout=TIMEOUT
    )

    assert restore.status_code == 200

    print("PASS: Inactive location automatically closes bookings")


def test_cannot_open_booking_for_inactive_location(admin_headers, test_location):
    location_id = test_location["id"]

    deactivate = requests.patch(
        f"{BASE_URL}/locations/{location_id}/status",
        json={"is_active": False},
        headers=admin_headers,
        timeout=TIMEOUT
    )

    assert deactivate.status_code == 200

    try:
        response = requests.patch(
            f"{BASE_URL}/locations/{location_id}/booking-status",
            json={"is_booking_open": True},
            headers=admin_headers,
            timeout=TIMEOUT
        )

        assert response.status_code == 400
        assert "Inactive market" in response.text

        print("PASS: Inactive location cannot open bookings")

    finally:
        requests.patch(
            f"{BASE_URL}/locations/{location_id}/status",
            json={"is_active": True},
            headers=admin_headers,
            timeout=TIMEOUT
        )


def test_location_not_found(admin_headers):
    response = requests.get(
        f"{BASE_URL}/locations/999999999",
        headers=admin_headers,
        timeout=TIMEOUT
    )

    assert response.status_code == 404

    print("PASS: Invalid location ID rejected")


# ---------------- STALL TESTS ----------------

def test_get_all_stalls(admin_headers, test_stall):
    response = requests.get(
        f"{BASE_URL}/stalls/",
        headers=admin_headers,
        timeout=TIMEOUT
    )

    assert response.status_code == 200
    assert isinstance(response.json(), list)

    print("PASS: Get all stalls")


def test_get_stalls_by_location(admin_headers, test_location, test_stall):
    response = requests.get(
        f"{BASE_URL}/stalls/location/{test_location['id']}",
        headers=admin_headers,
        timeout=TIMEOUT
    )

    assert response.status_code == 200
    assert any(
        item["id"] == test_stall["id"]
        for item in response.json()
    )

    print("PASS: Get stalls by location")


def test_get_single_stall(admin_headers, test_stall):
    response = requests.get(
        f"{BASE_URL}/stalls/{test_stall['id']}",
        headers=admin_headers,
        timeout=TIMEOUT
    )

    assert response.status_code == 200
    assert response.json()["id"] == test_stall["id"]

    print("PASS: Get single stall")


def test_update_stall(admin_headers, test_stall):
    payload = {
        "stall_number": test_stall["stall_number"] + "-EDIT",
        "stall_size": "12x12",
        "category": "Fruits",
        "total_table_count": 8
    }

    response = requests.put(
        f"{BASE_URL}/stalls/{test_stall['id']}",
        json=payload,
        headers=admin_headers,
        timeout=TIMEOUT
    )

    assert response.status_code == 200, response.text

    data = response.json()

    assert data["stall_number"] == payload["stall_number"]
    assert data["total_table_count"] == 8
    assert data["category"] == "Fruits"

    print("PASS: Update stall")


def test_duplicate_stall_rejected(admin_headers, test_stall):

    # Fetch the latest stall details because an earlier test
    # may have updated its stall number.
    existing_response = requests.get(
        f"{BASE_URL}/stalls/{test_stall['id']}",
        headers=admin_headers,
        timeout=TIMEOUT
    )

    assert existing_response.status_code == 200

    existing_stall = existing_response.json()

    payload = {
        "location_id": existing_stall["location_id"],
        "stall_number": existing_stall["stall_number"],
        "stall_size": "10x10",
        "category": "Vegetables",
        "total_table_count": 3
    }

    response = requests.post(
        f"{BASE_URL}/stalls/",
        json=payload,
        headers=admin_headers,
        timeout=TIMEOUT
    )

    assert response.status_code == 409

    print("PASS: Duplicate stall number rejected")

def test_zero_table_capacity_rejected(admin_headers, test_location):
    payload = {
        "location_id": test_location["id"],
        "stall_number": f"INVALID-{int(time.time())}",
        "stall_size": "10x10",
        "category": "Test",
        "total_table_count": 0
    }

    response = requests.post(
        f"{BASE_URL}/stalls/",
        json=payload,
        headers=admin_headers,
        timeout=TIMEOUT
    )

    assert response.status_code == 422

    print("PASS: Zero table capacity rejected")


def test_deactivate_and_reactivate_stall(admin_headers, test_stall):
    stall_id = test_stall["id"]

    deactivate = requests.patch(
        f"{BASE_URL}/stalls/{stall_id}/status",
        json={"is_active": False},
        headers=admin_headers,
        timeout=TIMEOUT
    )

    assert deactivate.status_code == 200
    assert deactivate.json()["is_active"] is False

    activate = requests.patch(
        f"{BASE_URL}/stalls/{stall_id}/status",
        json={"is_active": True},
        headers=admin_headers,
        timeout=TIMEOUT
    )

    assert activate.status_code == 200
    assert activate.json()["is_active"] is True

    print("PASS: Stall deactivate and reactivate")


def test_cannot_add_stall_to_inactive_location(admin_headers, test_location):
    location_id = test_location["id"]

    deactivate = requests.patch(
        f"{BASE_URL}/locations/{location_id}/status",
        json={"is_active": False},
        headers=admin_headers,
        timeout=TIMEOUT
    )

    assert deactivate.status_code == 200

    try:
        payload = {
            "location_id": location_id,
            "stall_number": f"BLOCKED-{int(time.time())}",
            "stall_size": "10x10",
            "category": "Test",
            "total_table_count": 2
        }

        response = requests.post(
            f"{BASE_URL}/stalls/",
            json=payload,
            headers=admin_headers,
            timeout=TIMEOUT
        )

        assert response.status_code == 400
        assert "inactive location" in response.text.lower()

        print("PASS: Cannot add stall to inactive location")

    finally:
        requests.patch(
            f"{BASE_URL}/locations/{location_id}/status",
            json={"is_active": True},
            headers=admin_headers,
            timeout=TIMEOUT
        )


def test_cannot_activate_stall_under_inactive_location(
    admin_headers, test_location, test_stall
):
    location_id = test_location["id"]
    stall_id = test_stall["id"]

    requests.patch(
        f"{BASE_URL}/stalls/{stall_id}/status",
        json={"is_active": False},
        headers=admin_headers,
        timeout=TIMEOUT
    )

    requests.patch(
        f"{BASE_URL}/locations/{location_id}/status",
        json={"is_active": False},
        headers=admin_headers,
        timeout=TIMEOUT
    )

    try:
        response = requests.patch(
            f"{BASE_URL}/stalls/{stall_id}/status",
            json={"is_active": True},
            headers=admin_headers,
            timeout=TIMEOUT
        )

        assert response.status_code == 400

        print("PASS: Cannot activate stall under inactive location")

    finally:
        requests.patch(
            f"{BASE_URL}/locations/{location_id}/status",
            json={"is_active": True},
            headers=admin_headers,
            timeout=TIMEOUT
        )

        requests.patch(
            f"{BASE_URL}/stalls/{stall_id}/status",
            json={"is_active": True},
            headers=admin_headers,
            timeout=TIMEOUT
        )


def test_stall_not_found(admin_headers):
    response = requests.get(
        f"{BASE_URL}/stalls/999999999",
        headers=admin_headers,
        timeout=TIMEOUT
    )

    assert response.status_code == 404

    print("PASS: Invalid stall ID rejected")


@pytest.mark.parametrize(
    "endpoint,method",
    [
        ("/locations/", "GET"),
        ("/stalls/", "GET"),
        ("/reports/bookings", "GET"),
    ]
)
def test_location_stall_read_requires_login(endpoint, method):
    response = requests.request(
        method,
        BASE_URL + endpoint,
        timeout=TIMEOUT
    )

    assert response.status_code in (401, 403)

    print(f"PASS: Login required for {endpoint}")

