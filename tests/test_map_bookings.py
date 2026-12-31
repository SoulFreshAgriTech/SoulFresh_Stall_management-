"""Bookings on the stall map. Adds a customer and bookings: use a test database."""
import requests

from tests.helpers import BASE_URL, TIMEOUT
from tests.test_booking_apis import admin_headers, create_booking, test_data


def test_booking_is_shown_and_protects_the_stall(admin_headers, test_data):
    def send(method, path, **options):
        return requests.request(
            method, BASE_URL + path, headers=admin_headers, timeout=TIMEOUT,
            **options
        )

    booking = create_booking(admin_headers, test_data)
    assert booking.status_code == 201, booking.text
    booking = booking.json()
    assert booking["created_by"] == send("GET", "/auth/me").json()["id"]

    path = f"/locations/{booking['location_id']}/layout"
    day = {"date": booking["booking_date"]}
    stalls = send("GET", path, params=day).json()["stalls"]
    stall = next(s for s in stalls if s["id"] == booking["stall_id"])

    assert stall["booking"]["id"] == booking["id"]
    assert {"customer_id", "customer_name", "customer_mobile", "table_count",
            "total_charges"} <= set(stall["booking"])

    bazaar = next(
        b for b in send("GET", "/areas/bazaars", params=day).json()
        if b["id"] == booking["location_id"]
    )
    assert bazaar["booked_stalls"] == 1

    def remove():
        return send("PUT", path, json={
            "layout_width": 200, "layout_height": 200, "stalls": [],
            "removed_stall_ids": [stall["id"]]
        })

    assert remove().status_code == 409
    send("PATCH", f"/bookings/{booking['id']}/cancel")

    # It was booked once, so it is switched off and its history stays
    assert remove().status_code == 200
    assert send("GET", f"/stalls/{stall['id']}").json()["is_active"] is False
    assert send("GET", f"/bookings/{booking['id']}").status_code == 200

    # Its number can be used again on the map
    again = send("PUT", path, json={
        "layout_width": 200, "layout_height": 200, "stalls": [{
            "stall_number": stall["stall_number"], "total_table_count": 1,
            "pos_x": 1, "pos_y": 1
        }]
    }).json()["stalls"]
    same = [s for s in again if s["stall_number"] == stall["stall_number"]]
    assert [(s["id"], s["is_active"]) for s in same] == [(stall["id"], True)]
