
import os
import time
from datetime import date, timedelta
from decimal import Decimal

import pytest
import requests

from tests.helpers import get_test_area_id

BASE_URL = "http://127.0.0.1:8003"
TIMEOUT = 15


def unique_mobile():
    return "9" + str(time.time_ns())[-9:]


@pytest.fixture(scope="module")
def admin_headers():
    username = os.getenv("MAIN_ADMIN_USERNAME")
    password = os.getenv("MAIN_ADMIN_PASSWORD")

    if not username or not password:
        pytest.fail("Set MAIN_ADMIN_USERNAME and MAIN_ADMIN_PASSWORD")

    response = requests.post(
        f"{BASE_URL}/auth/login",
        json={"username": username, "password": password},
        timeout=TIMEOUT
    )

    assert response.status_code == 200, response.text

    return {
        "Authorization": f"Bearer {response.json()['access_token']}"
    }


@pytest.fixture
def test_data(admin_headers):
    # Create customer 1
    customer_response = requests.post(
        f"{BASE_URL}/customers/",
        json={
            "name": "Booking Test Customer",
            "mobile": unique_mobile(),
            "address": "Test Address",
            "product_type": "Vegetables",
            "aadhaar_last4": "1234"
        },
        headers=admin_headers,
        timeout=TIMEOUT
    )
    assert customer_response.status_code == 201, customer_response.text
    customer = customer_response.json()

    # Create customer 2
    customer2_response = requests.post(
        f"{BASE_URL}/customers/",
        json={
            "name": "Booking Test Customer Two",
            "mobile": unique_mobile(),
            "address": "Test Address",
            "product_type": "Vegetables",
            "aadhaar_last4": "1234"
        },
        headers=admin_headers,
        timeout=TIMEOUT
    )
    assert customer2_response.status_code == 201, customer2_response.text
    customer2 = customer2_response.json()

    # Create location
    location_response = requests.post(
        f"{BASE_URL}/locations/",
        json={
            "area_id": get_test_area_id(admin_headers),
            "location_name": f"Booking Test Market {time.time_ns()}",
            "address": "Test Address",
            "city": "Pune",
            "market_type": "DAILY",
            "opening_days": ["Monday", "Tuesday"]
        },
        headers=admin_headers,
        timeout=TIMEOUT
    )
    assert location_response.status_code == 201, location_response.text
    location = location_response.json()

    # Create stall 1
    stall_response = requests.post(
        f"{BASE_URL}/stalls/",
        json={
            "location_id": location["id"],
            "stall_number": f"B-{time.time_ns()}",
            "stall_size": "10x10",
            "category": "Vegetables",
            "total_table_count": 4
        },
        headers=admin_headers,
        timeout=TIMEOUT
    )
    assert stall_response.status_code == 201, stall_response.text
    stall = stall_response.json()

    # Create stall 2
    stall2_response = requests.post(
        f"{BASE_URL}/stalls/",
        json={
            "location_id": location["id"],
            "stall_number": f"C-{time.time_ns()}",
            "stall_size": "10x10",
            "category": "Fruits",
            "total_table_count": 4
        },
        headers=admin_headers,
        timeout=TIMEOUT
    )
    assert stall2_response.status_code == 201, stall2_response.text
    stall2 = stall2_response.json()

    return {
        "customer": customer,
        "customer2": customer2,
        "location": location,
        "stall": stall,
        "stall2": stall2,
        "booking_date": (date.today() + timedelta(days=90)).isoformat()
    }


def create_booking(headers, data, customer=None, stall=None, booking_date=None):
    payload = {
        "customer_id": customer or data["customer"]["id"],
        "location_id": data["location"]["id"],
        "stall_id": stall or data["stall"]["id"],
        "booking_date": booking_date or data["booking_date"],
        "table_count": 2,
        "stall_charge": 500,
        "per_table_charge": 100
    }

    return requests.post(
        f"{BASE_URL}/bookings/",
        json=payload,
        headers=headers,
        timeout=TIMEOUT
    )


def test_create_booking_and_charge_calculation(admin_headers, test_data):
    response = create_booking(admin_headers, test_data)

    assert response.status_code == 201, response.text

    booking = response.json()

    assert booking["booking_status"] == "CONFIRMED"
    assert booking["table_count"] == 2
    assert Decimal(str(booking["total_charges"])) == Decimal("700.00")

    print("PASS: Booking created and total charge calculated correctly")


def test_duplicate_stall_booking_rejected(admin_headers, test_data):
    first = create_booking(admin_headers, test_data)
    assert first.status_code == 201, first.text

    second = create_booking(
        admin_headers,
        test_data,
        customer=test_data["customer2"]["id"]
    )

    assert second.status_code == 409
    print("PASS: Same stall cannot be booked twice on same date")


def test_duplicate_customer_booking_rejected(admin_headers, test_data):
    first = create_booking(admin_headers, test_data)
    assert first.status_code == 201, first.text

    second = create_booking(
        admin_headers,
        test_data,
        stall=test_data["stall2"]["id"]
    )

    assert second.status_code == 409
    print("PASS: Same customer cannot book two stalls on same date")


def test_cancel_booking_releases_slot(admin_headers, test_data):
    first = create_booking(admin_headers, test_data)
    assert first.status_code == 201, first.text

    booking_id = first.json()["id"]

    cancel = requests.patch(
        f"{BASE_URL}/bookings/{booking_id}/cancel",
        headers=admin_headers,
        timeout=TIMEOUT
    )

    assert cancel.status_code == 200, cancel.text
    assert cancel.json()["booking_status"] == "CANCELLED"

    # Same stall and date should now be available to another customer.
    second = create_booking(
        admin_headers,
        test_data,
        customer=test_data["customer2"]["id"]
    )

    assert second.status_code == 201, second.text
    print("PASS: Cancelled booking releases stall slot")


def test_cancel_already_cancelled_booking_rejected(admin_headers, test_data):
    response = create_booking(admin_headers, test_data)
    assert response.status_code == 201, response.text

    booking_id = response.json()["id"]

    first_cancel = requests.patch(
        f"{BASE_URL}/bookings/{booking_id}/cancel",
        headers=admin_headers,
        timeout=TIMEOUT
    )
    assert first_cancel.status_code == 200

    second_cancel = requests.patch(
        f"{BASE_URL}/bookings/{booking_id}/cancel",
        headers=admin_headers,
        timeout=TIMEOUT
    )

    assert second_cancel.status_code == 400
    print("PASS: Already cancelled booking cannot be cancelled again")


def test_get_all_bookings(admin_headers, test_data):
    created = create_booking(admin_headers, test_data)
    assert created.status_code == 201, created.text

    response = requests.get(
        f"{BASE_URL}/bookings/",
        headers=admin_headers,
        timeout=TIMEOUT
    )

    assert response.status_code == 200
    assert isinstance(response.json(), list)
    print("PASS: Get all bookings")


def test_get_booking_by_id(admin_headers, test_data):
    created = create_booking(admin_headers, test_data)
    assert created.status_code == 201, created.text

    booking_id = created.json()["id"]

    response = requests.get(
        f"{BASE_URL}/bookings/{booking_id}",
        headers=admin_headers,
        timeout=TIMEOUT
    )

    assert response.status_code == 200
    assert response.json()["id"] == booking_id
    print("PASS: Get booking by ID")


def test_booking_not_found(admin_headers):
    response = requests.get(
        f"{BASE_URL}/bookings/99999999",
        headers=admin_headers,
        timeout=TIMEOUT
    )

    assert response.status_code == 404
    print("PASS: Unknown booking returns 404")


def test_table_count_cannot_exceed_capacity(admin_headers, test_data):
    payload = {
        "customer_id": test_data["customer"]["id"],
        "location_id": test_data["location"]["id"],
        "stall_id": test_data["stall"]["id"],
        "booking_date": test_data["booking_date"],
        "table_count": 5,
        "stall_charge": 500,
        "per_table_charge": 100
    }

    response = requests.post(
        f"{BASE_URL}/bookings/",
        json=payload,
        headers=admin_headers,
        timeout=TIMEOUT
    )

    assert response.status_code == 400
    print("PASS: Table count above stall capacity rejected")


def test_zero_table_count_rejected(admin_headers, test_data):
    payload = {
        "customer_id": test_data["customer"]["id"],
        "location_id": test_data["location"]["id"],
        "stall_id": test_data["stall"]["id"],
        "booking_date": test_data["booking_date"],
        "table_count": 0,
        "stall_charge": 500,
        "per_table_charge": 100
    }

    response = requests.post(
        f"{BASE_URL}/bookings/",
        json=payload,
        headers=admin_headers,
        timeout=TIMEOUT
    )

    assert response.status_code == 422
    print("PASS: Zero table count rejected")


def test_negative_charges_rejected(admin_headers, test_data):
    payload = {
        "customer_id": test_data["customer"]["id"],
        "location_id": test_data["location"]["id"],
        "stall_id": test_data["stall"]["id"],
        "booking_date": test_data["booking_date"],
        "table_count": 1,
        "stall_charge": -100,
        "per_table_charge": 100
    }

    response = requests.post(
        f"{BASE_URL}/bookings/",
        json=payload,
        headers=admin_headers,
        timeout=TIMEOUT
    )

    assert response.status_code == 422
    print("PASS: Negative charges rejected")


def test_closed_location_booking_rejected(admin_headers, test_data):
    close_response = requests.patch(
        f"{BASE_URL}/locations/{test_data['location']['id']}/booking-status",
        json={"is_booking_open": False},
        headers=admin_headers,
        timeout=TIMEOUT
    )
    assert close_response.status_code == 200, close_response.text

    response = create_booking(admin_headers, test_data)

    assert response.status_code == 400
    print("PASS: Booking rejected when location is closed")


def test_inactive_stall_booking_rejected(admin_headers, test_data):
    status_response = requests.patch(
        f"{BASE_URL}/stalls/{test_data['stall']['id']}/status",
        json={"is_active": False},
        headers=admin_headers,
        timeout=TIMEOUT
    )
    assert status_response.status_code == 200, status_response.text

    response = create_booking(admin_headers, test_data)

    assert response.status_code == 404
    print("PASS: Booking rejected for inactive stall")


def test_inactive_location_booking_rejected(admin_headers, test_data):
    status_response = requests.patch(
        f"{BASE_URL}/locations/{test_data['location']['id']}/status",
        json={"is_active": False},
        headers=admin_headers,
        timeout=TIMEOUT
    )
    assert status_response.status_code == 200, status_response.text

    response = create_booking(admin_headers, test_data)

    assert response.status_code == 404
    print("PASS: Booking rejected for inactive location")


def test_update_booking(admin_headers, test_data):
    created = create_booking(admin_headers, test_data)
    assert created.status_code == 201, created.text

    booking_id = created.json()["id"]

    response = requests.put(
        f"{BASE_URL}/bookings/{booking_id}",
        json={
            "table_count": 3,
            "stall_charge": 600,
            "per_table_charge": 100
        },
        headers=admin_headers,
        timeout=TIMEOUT
    )

    assert response.status_code == 200, response.text
    updated = response.json()

    assert updated["table_count"] == 3
    assert Decimal(str(updated["total_charges"])) == Decimal("900.00")
    print("PASS: Booking updated and total recalculated")


def test_update_booking_without_data_rejected(admin_headers, test_data):
    created = create_booking(admin_headers, test_data)
    assert created.status_code == 201, created.text

    booking_id = created.json()["id"]

    response = requests.put(
        f"{BASE_URL}/bookings/{booking_id}",
        json={},
        headers=admin_headers,
        timeout=TIMEOUT
    )

    assert response.status_code == 400
    print("PASS: Empty booking update rejected")


def test_update_cancelled_booking_rejected(admin_headers, test_data):
    created = create_booking(admin_headers, test_data)
    assert created.status_code == 201, created.text

    booking_id = created.json()["id"]

    cancel = requests.patch(
        f"{BASE_URL}/bookings/{booking_id}/cancel",
        headers=admin_headers,
        timeout=TIMEOUT
    )
    assert cancel.status_code == 200

    response = requests.put(
        f"{BASE_URL}/bookings/{booking_id}",
        json={"table_count": 1},
        headers=admin_headers,
        timeout=TIMEOUT
    )

    assert response.status_code == 400
    print("PASS: Cancelled booking cannot be updated")


@pytest.mark.parametrize(
    "method,path",
    [
        ("GET", "/bookings/"),
        ("GET", "/bookings/99999999"),
        ("POST", "/bookings/"),
        ("PUT", "/bookings/99999999"),
        ("PATCH", "/bookings/99999999/cancel")
    ]
)
def test_booking_endpoints_require_login(method, path):
    response = requests.request(
        method,
        f"{BASE_URL}{path}",
        json={},
        timeout=TIMEOUT
    )

    assert response.status_code in (401, 403)
    print(f"PASS: Login required for {method} {path}")

