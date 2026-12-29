
import os
import pytest
import requests

BASE_URL = "http://127.0.0.1:8003"
TIMEOUT = 15

MAIN_ADMIN_USERNAME = os.getenv("MAIN_ADMIN_USERNAME")
MAIN_ADMIN_PASSWORD = os.getenv("MAIN_ADMIN_PASSWORD")


@pytest.fixture(scope="module")
def admin_headers():
    assert MAIN_ADMIN_USERNAME, "MAIN_ADMIN_USERNAME environment variable missing"
    assert MAIN_ADMIN_PASSWORD, "MAIN_ADMIN_PASSWORD environment variable missing"

    response = requests.post(
        f"{BASE_URL}/auth/login",
        json={
            "username": MAIN_ADMIN_USERNAME,
            "password": MAIN_ADMIN_PASSWORD
        },
        timeout=TIMEOUT
    )

    assert response.status_code == 200, (
        f"Admin login failed: {response.status_code} {response.text}"
    )

    token = response.json().get("access_token")
    assert token, "Access token missing from login response"

    return {"Authorization": f"Bearer {token}"}


REPORTS = [
    (
        "/reports/bookings",
        [
            "total_bookings",
            "confirmed_bookings",
            "cancelled_bookings",
            "total_confirmed_booking_amount",
            "records",
        ],
    ),
    (
        "/reports/payments",
        [
            "total_payment_records",
            "total_collection",
            "records",
        ],
    ),
    (
        "/reports/outstanding",
        [
            "total_outstanding_bookings",
            "total_outstanding_amount",
            "records",
        ],
    ),
    (
        "/reports/location-summary",
        [
            "total_locations",
            "locations",
        ],
    ),
]


@pytest.mark.parametrize("endpoint,expected_keys", REPORTS)
def test_report_endpoint(admin_headers, endpoint, expected_keys):
    response = requests.get(
        BASE_URL + endpoint,
        headers=admin_headers,
        timeout=TIMEOUT,
        )

    print(f"\n{endpoint} STATUS: {response.status_code}")

    assert response.status_code == 200, response.text

    data = response.json()

    for key in expected_keys:
        assert key in data, f"{key} missing from {endpoint} response"

    assert isinstance(data[expected_keys[-1]], list)

    print(f"PASS: {endpoint}")


@pytest.mark.parametrize(
    "endpoint",
    [
        "/reports/bookings",
        "/reports/payments",
        "/reports/outstanding",
        "/reports/location-summary",
    ],
)
def test_invalid_date_range(admin_headers, endpoint):
    response = requests.get(
        BASE_URL + endpoint,
        params={
            "start_date": "2026-12-26",
            "end_date": "2026-12-01",
        },
        headers=admin_headers,
        timeout=TIMEOUT,
        )

    print(f"\nINVALID DATE {endpoint}: {response.status_code}")

    assert response.status_code == 400
    assert "Start date cannot be greater than end date" in response.text

    print(f"PASS: Invalid date rejected for {endpoint}")


@pytest.mark.parametrize("endpoint,expected_keys", REPORTS)
def test_report_without_login(endpoint, expected_keys):
    response = requests.get(
        BASE_URL + endpoint,
        timeout=TIMEOUT,
        )

    assert response.status_code in (401, 403)

    print(f"PASS: Unauthorized access blocked for {endpoint}")


def test_booking_report_with_date_filter(admin_headers):
    response = requests.get(
        BASE_URL + "/reports/bookings",
        params={
            "start_date": "2026-01-01",
            "end_date": "2027-12-31",
        },
        headers=admin_headers,
        timeout=TIMEOUT,
        )

    assert response.status_code == 200, response.text
    assert isinstance(response.json()["records"], list)

    print("PASS: Booking report date filter")


def test_payment_report_with_date_filter(admin_headers):
    response = requests.get(
        BASE_URL + "/reports/payments",
        params={
            "start_date": "2026-01-01",
            "end_date": "2027-12-31",
        },
        headers=admin_headers,
        timeout=TIMEOUT,
        )

    assert response.status_code == 200, response.text
    assert isinstance(response.json()["records"], list)

    print("PASS: Payment report date filter")


def test_outstanding_report_with_date_filter(admin_headers):
    response = requests.get(
        BASE_URL + "/reports/outstanding",
        params={
            "start_date": "2026-01-01",
            "end_date": "2027-12-31",
        },
        headers=admin_headers,
        timeout=TIMEOUT,
        )

    assert response.status_code == 200, response.text
    assert isinstance(response.json()["records"], list)

    print("PASS: Outstanding report date filter")


def test_location_report_with_date_filter(admin_headers):
    response = requests.get(
        BASE_URL + "/reports/location-summary",
        params={
            "start_date": "2026-01-01",
            "end_date": "2027-12-31",
        },
        headers=admin_headers,
        timeout=TIMEOUT,
        )

    assert response.status_code == 200, response.text
    assert isinstance(response.json()["locations"], list)

    print("PASS: Location summary date filter")

