
import os
import pytest
import requests
from io import BytesIO
from openpyxl import load_workbook

BASE_URL = "http://127.0.0.1:8003"
TIMEOUT = 30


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

    token = response.json()["access_token"]

    return {"Authorization": f"Bearer {token}"}


def test_get_export_sheets(admin_headers):
    response = requests.get(
        f"{BASE_URL}/exports/sheets",
        headers=admin_headers,
        timeout=TIMEOUT
    )

    assert response.status_code == 200, response.text

    data = response.json()

    assert data["total_sheets"] == 13
    assert len(data["available_sheets"]) == 13


def test_export_all_sheets(admin_headers):
    response = requests.get(
        f"{BASE_URL}/exports/excel",
        params={"download_all": "true"},
        headers=admin_headers,
        timeout=TIMEOUT
    )

    assert response.status_code == 200, response.text

    workbook = load_workbook(
        BytesIO(response.content),
        read_only=True
    )

    expected_sheets = [
        "Market Opening & Setup",
        "Stall Master",
        "Stall Arrangement",
        "Booking Register",
        "Booking History",
        "Payment Register",
        "Booking Payment Summary",
        "Location Summary",
        "Available Stall",
        "Daily Collection",
        "Customer Booking History",
        "Stall Occupancy",
        "Cancelled Booking",
    ]

    assert workbook.sheetnames == expected_sheets
    workbook.close()


def test_export_selected_sheets(admin_headers):
    response = requests.get(
        f"{BASE_URL}/exports/excel",
        params=[
            ("sheets", "Stall Master"),
            ("sheets", "Booking Register"),
        ],
        headers=admin_headers,
        timeout=TIMEOUT
    )

    assert response.status_code == 200, response.text

    workbook = load_workbook(
        BytesIO(response.content),
        read_only=True
    )

    assert workbook.sheetnames == [
        "Stall Master",
        "Booking Register"
    ]

    workbook.close()


def test_export_without_selection_rejected(admin_headers):
    response = requests.get(
        f"{BASE_URL}/exports/excel",
        headers=admin_headers,
        timeout=TIMEOUT
    )

    assert response.status_code == 400


def test_invalid_sheet_name_rejected(admin_headers):
    response = requests.get(
        f"{BASE_URL}/exports/excel",
        params={"sheets": "Invalid Sheet"},
        headers=admin_headers,
        timeout=TIMEOUT
    )

    assert response.status_code == 400


def test_invalid_date_range_rejected(admin_headers):
    response = requests.get(
        f"{BASE_URL}/exports/excel",
        params={
            "download_all": "true",
            "start_date": "2026-12-26",
            "end_date": "2026-12-01"
        },
        headers=admin_headers,
        timeout=TIMEOUT
    )

    assert response.status_code == 400


def test_export_requires_login():
    response = requests.get(
        f"{BASE_URL}/exports/sheets",
        timeout=TIMEOUT
    )

    assert response.status_code in (401, 403)

