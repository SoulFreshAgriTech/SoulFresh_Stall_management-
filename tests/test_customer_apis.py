
import os
import time
import pytest
import requests

BASE_URL = "http://127.0.0.1:8003"
TIMEOUT = 15


@pytest.fixture(scope="module")
def admin_headers():
    username = os.getenv("MAIN_ADMIN_USERNAME")
    password = os.getenv("MAIN_ADMIN_PASSWORD")

    if not username or not password:
        pytest.fail(
            "Set MAIN_ADMIN_USERNAME and MAIN_ADMIN_PASSWORD environment variables"
        )

    response = requests.post(
        f"{BASE_URL}/auth/login",
        json={"username": username, "password": password},
        timeout=TIMEOUT
    )

    assert response.status_code == 200, response.text
    token = response.json()["access_token"]

    return {"Authorization": f"Bearer {token}"}


@pytest.fixture
def customer(admin_headers):
    mobile = "9" + str(time.time_ns())[-9:]

    payload = {
        "name": "Test Customer",
        "mobile": mobile,
        "alternate_mobile": "9876543210",
        "address": "Pune",
        "pan_number": "abcde1234f",
        "business_name": "Test Business",
        "product_type": "Vegetables",
        "partner_name": "Test Partner",
        "partner_mobile": "9876543211"
    }

    response = requests.post(
        f"{BASE_URL}/customers/",
        json=payload,
        headers=admin_headers,
        timeout=TIMEOUT
    )

    assert response.status_code == 201, response.text
    return response.json()


def test_create_customer(admin_headers):
    mobile = "9" + str(time.time_ns())[-9:]

    payload = {
        "name": "New Test Customer",
        "mobile": mobile,
        "address": "Pune",
        "product_type": "Vegetables",
        "pan_number": "abcde1234f"
    }

    response = requests.post(
        f"{BASE_URL}/customers/",
        json=payload,
        headers=admin_headers,
        timeout=TIMEOUT
    )

    assert response.status_code == 201
    data = response.json()

    assert data["name"] == "New Test Customer"
    assert data["mobile"] == mobile
    assert data["is_active"] is True

    print("PASS: Customer created")


def test_duplicate_mobile_rejected(admin_headers, customer):
    payload = {
        "name": "Duplicate Customer",
        "mobile": customer["mobile"],
        "address": "Pune",
        "product_type": "Vegetables",
        "aadhaar_last4": "1234"
    }

    response = requests.post(
        f"{BASE_URL}/customers/",
        json=payload,
        headers=admin_headers,
        timeout=TIMEOUT
    )

    assert response.status_code == 409
    print("PASS: Duplicate mobile rejected")


def test_get_all_customers(admin_headers, customer):
    response = requests.get(
        f"{BASE_URL}/customers/",
        headers=admin_headers,
        timeout=TIMEOUT
    )

    assert response.status_code == 200
    assert isinstance(response.json(), list)
    print("PASS: Get all customers")


def test_search_customer_by_mobile(admin_headers, customer):
    response = requests.get(
        f"{BASE_URL}/customers/search",
        params={"mobile": customer["mobile"]},
        headers=admin_headers,
        timeout=TIMEOUT
    )

    assert response.status_code == 200
    assert response.json()["id"] == customer["id"]
    print("PASS: Search customer by mobile")


def test_search_customer_not_found(admin_headers):
    response = requests.get(
        f"{BASE_URL}/customers/search",
        params={"mobile": "9000000000"},
        headers=admin_headers,
        timeout=TIMEOUT
    )

    assert response.status_code == 404
    print("PASS: Unknown mobile returns 404")


def test_get_customer_by_id(admin_headers, customer):
    response = requests.get(
        f"{BASE_URL}/customers/{customer['id']}",
        headers=admin_headers,
        timeout=TIMEOUT
    )

    assert response.status_code == 200
    assert response.json()["id"] == customer["id"]
    print("PASS: Get customer by ID")


def test_update_customer(admin_headers, customer):
    payload = {
        "name": "Updated Test Customer",
        "pan_number": "abcde1234f"
    }

    response = requests.patch(
        f"{BASE_URL}/customers/{customer['id']}",
        json=payload,
        headers=admin_headers,
        timeout=TIMEOUT
    )

    assert response.status_code == 200
    assert response.json()["name"] == "Updated Test Customer"
    assert response.json()["pan_number"] == "ABCDE1234F"
    print("PASS: Customer updated")


def test_update_duplicate_mobile_rejected(admin_headers, customer):
    other_mobile = "9" + str(time.time_ns())[-9:]

    other = requests.post(
        f"{BASE_URL}/customers/",
        json={
            "name": "Other Customer", "mobile": other_mobile,
            "address": "Pune", "product_type": "Vegetables",
            "aadhaar_last4": "1234"
        },
        headers=admin_headers,
        timeout=TIMEOUT
    )

    assert other.status_code == 201, other.text

    response = requests.patch(
        f"{BASE_URL}/customers/{customer['id']}",
        json={"mobile": other_mobile},
        headers=admin_headers,
        timeout=TIMEOUT
    )

    assert response.status_code == 409
    print("PASS: Duplicate mobile update rejected")


def test_deactivate_and_reactivate_customer(admin_headers, customer):
    deactivate = requests.patch(
        f"{BASE_URL}/customers/{customer['id']}/status",
        json={"is_active": False},
        headers=admin_headers,
        timeout=TIMEOUT
    )

    assert deactivate.status_code == 200
    assert deactivate.json()["is_active"] is False

    default_list = requests.get(
        f"{BASE_URL}/customers/",
        headers=admin_headers,
        timeout=TIMEOUT
    )

    assert all(
        item["id"] != customer["id"]
        for item in default_list.json()
    )

    inactive_list = requests.get(
        f"{BASE_URL}/customers/",
        params={"include_inactive": True},
        headers=admin_headers,
        timeout=TIMEOUT
    )

    assert any(
        item["id"] == customer["id"]
        for item in inactive_list.json()
    )

    activate = requests.patch(
        f"{BASE_URL}/customers/{customer['id']}/status",
        json={"is_active": True},
        headers=admin_headers,
        timeout=TIMEOUT
    )

    assert activate.status_code == 200
    assert activate.json()["is_active"] is True

    print("PASS: Customer deactivate/reactivate")


def test_customer_not_found(admin_headers):
    response = requests.get(
        f"{BASE_URL}/customers/99999999",
        headers=admin_headers,
        timeout=TIMEOUT
    )

    assert response.status_code == 404
    print("PASS: Unknown customer returns 404")


@pytest.mark.parametrize(
    "method,path",
    [
        ("GET", "/customers/"),
        ("GET", "/customers/search?mobile=9000000000"),
        ("GET", "/customers/1"),
        ("POST", "/customers/"),
        ("PATCH", "/customers/1"),
        ("PATCH", "/customers/1/status")
    ]
)
def test_customer_endpoints_require_login(method, path):
    response = requests.request(
        method,
        f"{BASE_URL}{path}",
        json={"name": "Unauthorized", "mobile": "9000000000"},
        timeout=TIMEOUT
    )

    assert response.status_code in (401, 403)
    print(f"PASS: Login required for {method} {path}")

