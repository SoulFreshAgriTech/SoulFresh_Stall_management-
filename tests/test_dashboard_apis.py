
import os
import requests

BASE_URL = "http://127.0.0.1:8003"
TIMEOUT = 20

USERNAME = os.getenv("MAIN_ADMIN_USERNAME")
PASSWORD = os.getenv("MAIN_ADMIN_PASSWORD")


def login():

    assert USERNAME and PASSWORD, (
        "Admin credentials are not set."
    )

    response = requests.post(
        f"{BASE_URL}/auth/login",
        json={
            "username": USERNAME,
            "password": PASSWORD
        },
        timeout=TIMEOUT
    )

    assert response.status_code == 200, response.text

    token = response.json()["access_token"]

    return {
        "Authorization": f"Bearer {token}"
    }


def test_all_dashboard_apis():

    print("\nDASHBOARD TEST STARTED")

    headers = login()

    print("ADMIN LOGIN SUCCESSFUL")

    # TEST 1: Dashboard Summary

    response = requests.get(
        f"{BASE_URL}/dashboard/summary",
        headers=headers,
        timeout=TIMEOUT
    )

    print("\nSUMMARY STATUS:", response.status_code)

    assert response.status_code == 200, response.text

    summary = response.json()

    required_summary_fields = [
        "total_locations",
        "active_locations",
        "total_stalls",
        "active_stalls",
        "total_customers",
        "active_customers",
        "total_subadmins",
        "active_subadmins",
        "today_confirmed_bookings",
        "today_collection",
        "total_collection",
        "pending_payment_amount"
    ]

    for field in required_summary_fields:
        assert field in summary, f"Missing field: {field}"

    print("PASS: Dashboard Summary API")

    # TEST 2: Recent Bookings

    response = requests.get(
        f"{BASE_URL}/dashboard/recent-bookings?limit=10",
        headers=headers,
        timeout=TIMEOUT
    )

    print("\nRECENT BOOKINGS STATUS:", response.status_code)

    assert response.status_code == 200, response.text

    recent = response.json()

    assert "total_returned" in recent
    assert "bookings" in recent
    assert len(recent["bookings"]) <= 10

    print("PASS: Recent Bookings API")

    # TEST 3: Revenue

    response = requests.get(
        f"{BASE_URL}/dashboard/revenue",
        headers=headers,
        timeout=TIMEOUT
    )

    print("\nREVENUE STATUS:", response.status_code)

    assert response.status_code == 200, response.text

    revenue = response.json()

    assert len(revenue["daily"]) == 7
    assert len(revenue["weekly"]) == 8
    assert len(revenue["monthly"]) == 12

    print("PASS: Daily Revenue")
    print("PASS: Weekly Revenue")
    print("PASS: Monthly Revenue")

    # TEST 4: Location Summary

    response = requests.get(
        f"{BASE_URL}/dashboard/location-summary",
        headers=headers,
        timeout=TIMEOUT
    )

    print("\nLOCATION SUMMARY STATUS:", response.status_code)

    assert response.status_code == 200, response.text

    location_summary = response.json()

    assert "total_locations" in location_summary
    assert "locations" in location_summary

    assert (
            location_summary["total_locations"]
            == len(location_summary["locations"])
    )

    print("PASS: Location Summary API")

    print("\nALL DASHBOARD API TESTS PASSED")

