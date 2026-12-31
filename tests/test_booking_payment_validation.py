
import os
import requests
from decimal import Decimal

from tests.test_booking_apis import admin_headers, create_booking, test_data

BASE_URL = "http://127.0.0.1:8003"
TIMEOUT = 15

USERNAME = os.getenv("MAIN_ADMIN_USERNAME")
PASSWORD = os.getenv("MAIN_ADMIN_PASSWORD")


def api_get(path, headers):
    print(f"GET {path}", flush=True)
    response = requests.get(
        f"{BASE_URL}{path}",
        headers=headers,
        timeout=TIMEOUT
    )
    print("Response:", response.status_code, flush=True)
    return response


def login():
    print("\nLOGIN FUNCTION STARTED", flush=True)

    response = requests.post(
        f"{BASE_URL}/auth/login",
        json={
            "username": USERNAME,
            "password": PASSWORD
        },
        timeout=TIMEOUT
    )

    print("LOGIN RESPONSE:", response.status_code, flush=True)

    assert response.status_code == 200, (
        f"Login failed: {response.status_code} - {response.text}"
    )

    token = response.json()["access_token"]

    print("LOGIN SUCCESSFUL", flush=True)

    return {
        "Authorization": f"Bearer {token}"
    }


def test_booking_payment_validation(admin_headers, test_data):

    print("\nTEST STARTED", flush=True)

    assert USERNAME and PASSWORD, (
        "Set MAIN_ADMIN_USERNAME and MAIN_ADMIN_PASSWORD first"
    )

    print("CREDENTIALS FOUND", flush=True)

    # STEP 0: Make sure one booking with a payment exists
    booking = create_booking(admin_headers, test_data)
    assert booking.status_code == 201, booking.text

    payment = requests.post(
        f"{BASE_URL}/payments/",
        headers=admin_headers,
        json={
            "booking_id": booking.json()["id"],
            "amount": "100.00",
            "payment_mode": "CASH"
        },
        timeout=TIMEOUT
    )
    assert payment.status_code == 201, payment.text

    # STEP 1: Login
    headers = login()

    # STEP 2: Get all payments
    response = api_get("/payments/", headers)

    assert response.status_code == 200, response.text

    payments = response.json()

    assert payments, "No payment records found."

    print("Total payment records:", len(payments), flush=True)

    # STEP 3: Find a payment belonging to a confirmed booking
    selected_booking = None
    selected_summary = None

    for payment in payments:

        booking_id = payment["booking_id"]

        response = api_get(
            f"/bookings/{booking_id}",
            headers
        )

        if response.status_code != 200:
            continue

        booking = response.json()

        if booking.get("booking_status") != "CONFIRMED":
            continue

        summary_response = api_get(
            f"/payments/booking/{booking_id}/summary",
            headers
        )

        assert summary_response.status_code == 200, (
            summary_response.text
        )

        summary = summary_response.json()

        total_paid = Decimal(str(summary["total_paid"]))
        booking_total = Decimal(str(summary["booking_total"]))

        if total_paid > 0:
            selected_booking = booking
            selected_summary = summary
            break

    assert selected_booking is not None, (
        "No CONFIRMED booking with payment found."
    )

    booking_id = selected_booking["id"]

    total_paid = Decimal(str(selected_summary["total_paid"]))
    booking_total = Decimal(str(selected_summary["booking_total"]))

    print("\nSELECTED BOOKING:", booking_id, flush=True)
    print("BOOKING TOTAL:", booking_total, flush=True)
    print("ALREADY PAID:", total_paid, flush=True)

    # STEP 4: Calculate invalid new booking total
    new_total = total_paid - Decimal("0.01")

    assert new_total >= 0, "Invalid test amount"

    payload = {
        "stall_charge": float(new_total),
        "per_table_charge": 0,
        "table_count": 1
    }

    print("\nTEST UPDATE PAYLOAD:", payload, flush=True)

    # STEP 5: Try to update booking below paid amount
    print("\nSENDING INVALID BOOKING UPDATE...", flush=True)

    response = requests.put(
        f"{BASE_URL}/bookings/{booking_id}",
        headers=headers,
        json=payload,
        timeout=TIMEOUT
    )

    print("UPDATE RESPONSE:", response.status_code, flush=True)
    print("UPDATE BODY:", response.text, flush=True)

    assert response.status_code == 400, (
        f"Expected 400, got {response.status_code}: {response.text}"
    )

    print(
        "\nPASS: Booking total below already paid amount was rejected.",
        flush=True
    )

    # STEP 6: Verify original booking total remains unchanged
    response = api_get(
        f"/bookings/{booking_id}",
        headers
    )

    assert response.status_code == 200, response.text

    updated_booking = response.json()

    actual_total = Decimal(
        str(updated_booking["total_charges"])
    )

    assert actual_total == booking_total, (
        f"Booking total changed! Expected {booking_total}, "
        f"got {actual_total}"
    )

    print(
        "PASS: Original booking total remains unchanged.",
        flush=True
    )

    print("\nALL PAYMENT VALIDATION TESTS PASSED", flush=True)

