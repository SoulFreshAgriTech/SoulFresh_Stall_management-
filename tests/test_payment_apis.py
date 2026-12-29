
from decimal import Decimal

import pytest

from tests.test_booking_apis import (
    admin_headers,
    test_data,
    create_booking,
)


def make_booking(headers, data):
    response = create_booking(headers, data)
    assert response.status_code == 201, response.text
    return response.json()["id"]


def add_payment(headers, booking_id, amount, mode="CASH"):
    return __import__("requests").post(
        "http://127.0.0.1:8003/payments/",
        headers=headers,
        json={
            "booking_id": booking_id,
            "amount": str(amount),
            "payment_mode": mode,
            "notes": "Payment API test"
        }
    )


def test_create_partial_payment(admin_headers, test_data):
    booking_id = make_booking(admin_headers, test_data)

    response = add_payment(admin_headers, booking_id, "200.00")

    assert response.status_code == 201, response.text
    assert Decimal(str(response.json()["amount"])) == Decimal("200.00")


def test_multiple_payments_and_summary(admin_headers, test_data):
    booking_id = make_booking(admin_headers, test_data)

    first = add_payment(admin_headers, booking_id, "200.00")
    second = add_payment(admin_headers, booking_id, "300.00")

    assert first.status_code == 201, first.text
    assert second.status_code == 201, second.text

    response = __import__("requests").get(
        f"http://127.0.0.1:8003/payments/booking/{booking_id}/summary",
        headers=admin_headers
    )

    assert response.status_code == 200, response.text

    result = response.json()
    assert Decimal(str(result["total_paid"])) == Decimal("500.00")
    assert Decimal(str(result["pending_amount"])) == Decimal("200.00")
    assert result["payment_status"] == "PARTIALLY_PAID"


def test_overpayment_rejected(admin_headers, test_data):
    booking_id = make_booking(admin_headers, test_data)

    first = add_payment(admin_headers, booking_id, "650.00")
    assert first.status_code == 201, first.text

    second = add_payment(admin_headers, booking_id, "100.00")

    assert second.status_code == 400
    assert "exceeds pending amount" in second.json()["detail"].lower()


def test_exact_full_payment(admin_headers, test_data):
    booking_id = make_booking(admin_headers, test_data)

    response = add_payment(admin_headers, booking_id, "700.00")
    assert response.status_code == 201, response.text

    summary = __import__("requests").get(
        f"http://127.0.0.1:8003/payments/booking/{booking_id}/summary",
        headers=admin_headers
    )

    assert summary.status_code == 200
    result = summary.json()

    assert Decimal(str(result["total_paid"])) == Decimal("700.00")
    assert Decimal(str(result["pending_amount"])) == Decimal("0.00")
    assert result["payment_status"] == "PAID"


@pytest.mark.parametrize("amount", ["0", "-100"])
def test_invalid_payment_amount(admin_headers, test_data, amount):
    booking_id = make_booking(admin_headers, test_data)

    response = add_payment(admin_headers, booking_id, amount)

    assert response.status_code == 422


def test_payment_on_cancelled_booking_rejected(admin_headers, test_data):
    booking = create_booking(admin_headers, test_data)
    assert booking.status_code == 201, booking.text

    booking_id = booking.json()["id"]

    cancel = __import__("requests").patch(
        f"http://127.0.0.1:8003/bookings/{booking_id}/cancel",
        headers=admin_headers
    )
    assert cancel.status_code == 200, cancel.text

    payment = add_payment(admin_headers, booking_id, "100.00")

    assert payment.status_code == 400
    assert "cancelled" in payment.json()["detail"].lower()


def test_get_all_payments(admin_headers, test_data):
    booking_id = make_booking(admin_headers, test_data)

    payment = add_payment(admin_headers, booking_id, "100.00")
    assert payment.status_code == 201

    response = __import__("requests").get(
        "http://127.0.0.1:8003/payments/",
        headers=admin_headers
    )

    assert response.status_code == 200
    assert isinstance(response.json(), list)


def test_get_payment_by_id(admin_headers, test_data):
    booking_id = make_booking(admin_headers, test_data)

    payment = add_payment(admin_headers, booking_id, "100.00")
    payment_id = payment.json()["id"]

    response = __import__("requests").get(
        f"http://127.0.0.1:8003/payments/{payment_id}",
        headers=admin_headers
    )

    assert response.status_code == 200
    assert response.json()["id"] == payment_id


def test_get_payments_by_booking(admin_headers, test_data):
    booking_id = make_booking(admin_headers, test_data)

    add_payment(admin_headers, booking_id, "100.00")
    add_payment(admin_headers, booking_id, "200.00")

    response = __import__("requests").get(
        f"http://127.0.0.1:8003/payments/booking/{booking_id}",
        headers=admin_headers
    )

    assert response.status_code == 200
    assert len(response.json()) == 2


def test_unpaid_summary(admin_headers, test_data):
    booking_id = make_booking(admin_headers, test_data)

    response = __import__("requests").get(
        f"http://127.0.0.1:8003/payments/booking/{booking_id}/summary",
        headers=admin_headers
    )

    assert response.status_code == 200
    assert response.json()["payment_status"] == "UNPAID"


def test_payment_for_unknown_booking(admin_headers):
    response = add_payment(admin_headers, 99999999, "100.00")

    assert response.status_code == 404


def test_payment_api_requires_login():
    import requests

    response = requests.get("http://127.0.0.1:8003/payments/")

    assert response.status_code in (401, 403)

