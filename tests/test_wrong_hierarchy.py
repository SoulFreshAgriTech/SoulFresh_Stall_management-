
import os
import time
import requests

BASE_URL = "http://127.0.0.1:8003"
TOKEN = os.getenv("ADMIN_TOKEN")

if not TOKEN:
    raise RuntimeError("ADMIN_TOKEN not found. Set your Main Admin token.")

session = requests.Session()
session.headers.update({
    "Authorization": f"Bearer {TOKEN}",
    "Content-Type": "application/json"
})


def check(condition, message):
    if not condition:
        raise AssertionError(message)
    print(f"PASS: {message}")


def main():
    print("\n===== WRONG HIERARCHY TESTING =====\n")

    unique = str(int(time.time()))

    # 1. Create temporary Main Location
    main_data = {
        "name": f"ZZ Hierarchy Test Main {unique}",
        "city": "Pune",
        "state": "Maharashtra",
        "description": "Temporary API testing"
    }

    response = session.post(
        f"{BASE_URL}/main-locations/",
        json=main_data
    )

    check(
        response.status_code == 201,
        f"Create Main Location: HTTP {response.status_code} {response.text}"
    )

    main_id = response.json()["id"]
    print("New Main Location ID:", main_id)

    # 2. Create Area under new Main Location
    area_data = {
        "main_location_id": main_id,
        "area_name": f"ZZ Hierarchy Test Area {unique}",
        "city": "Pune",
        "state": "Maharashtra",
        "description": "Temporary API testing"
    }

    response = session.post(
        f"{BASE_URL}/areas/",
        json=area_data
    )

    check(
        response.status_code == 201,
        f"Create Area: HTTP {response.status_code} {response.text}"
    )

    area_id = response.json()["id"]
    print("New Area ID:", area_id)

    # 3. Create Market using correct hierarchy
    market_data = {
        "main_location_id": main_id,
        "area_id": area_id,
        "location_name": f"ZZ Hierarchy Test Market {unique}",
        "address": "Testing Address, Pune",
        "city": "Pune",
        "market_type": "Weekly",
        "opening_days": ["Monday", "Friday"],
        "layout_type": "ROW",
        "planned_opening_date": None,
        "actual_opening_date": None
    }

    response = session.post(
        f"{BASE_URL}/locations/",
        json=market_data
    )

    check(
        response.status_code == 201,
        f"Create Market with correct hierarchy: HTTP {response.status_code} {response.text}"
    )

    market_id = response.json()["id"]
    print("New Market ID:", market_id)

    # 4. Wrong Main Location + Area combination
    # Existing Area ID 2 belongs to Main Location ID 1.
    # New Main Location must not be allowed to use Area ID 2.

    wrong_data = {
        **market_data,
        "area_id": 2,
        "location_name": f"ZZ Wrong Hierarchy Market {unique}"
    }

    response = session.post(
        f"{BASE_URL}/locations/",
        json=wrong_data
    )

    check(
        response.status_code == 400,
        f"Wrong Main Location + Area rejected: HTTP {response.status_code}"
    )

    print("Wrong hierarchy response:", response.text)

    # 5. Update existing test Market with wrong hierarchy
    wrong_update = {
        **market_data,
        "main_location_id": main_id,
        "area_id": 2,
        "location_name": f"ZZ Wrong Update Market {unique}"
    }

    response = session.put(
        f"{BASE_URL}/locations/{market_id}",
        json=wrong_update
    )

    check(
        response.status_code == 400,
        f"Wrong hierarchy during Market update rejected: HTTP {response.status_code}"
    )

    print("\n===== HIERARCHY TESTING COMPLETED =====")
    print("Temporary Main Location ID:", main_id)
    print("Temporary Area ID:", area_id)
    print("Temporary Market ID:", market_id)
    print("NOTE: No temporary records were deleted.")


if __name__ == "__main__":
    main()
