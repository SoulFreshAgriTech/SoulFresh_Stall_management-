
import os
import time
import requests

BASE_URL = "http://127.0.0.1:8003"
TOKEN = os.getenv("ADMIN_TOKEN")

if not TOKEN:
    raise RuntimeError(
        "ADMIN_TOKEN not found. Set your Main Admin token first."
    )

HEADERS = {
    "Authorization": f"Bearer {TOKEN}",
    "Content-Type": "application/json"
}

session = requests.Session()
session.headers.update(HEADERS)


def check(condition, message):
    if not condition:
        raise AssertionError(message)
    print(f"PASS: {message}")


def main():

    print("\n===== MARKET HIERARCHY TESTING =====\n")

    # 1. Get Main Locations
    response = session.get(f"{BASE_URL}/main-locations/")
    check(response.status_code == 200, "Get Main Locations")

    main_locations = response.json()

    active_main_locations = [
        item for item in main_locations
        if item.get("is_active")
    ]

    check(
        len(active_main_locations) > 0,
        "At least one active Main Location exists"
    )

    selected_main = active_main_locations[0]
    main_id = selected_main["id"]

    print("Selected Main Location:", selected_main["name"])

    # 2. Get Areas under selected Main Location
    response = session.get(
        f"{BASE_URL}/main-locations/{main_id}/areas"
    )

    check(response.status_code == 200, "Get Areas under Main Location")

    areas = response.json()

    active_areas = [
        area for area in areas
        if area.get("is_active")
    ]

    check(
        len(active_areas) > 0,
        "At least one active Area is linked to Main Location"
    )

    selected_area = active_areas[0]
    area_id = selected_area["id"]
    city = selected_area["city"]

    print("Selected Area:", selected_area["area_name"])
    print("Selected City:", city)

    # 3. Create Market
    unique_name = f"ZZ API Test Market {int(time.time())}"

    market_data = {
        "main_location_id": main_id,
        "area_id": area_id,
        "location_name": unique_name,
        "address": f"Testing Address, {city}",
        "city": city,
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
        f"Create Market (HTTP {response.status_code}): {response.text}"
    )

    market = response.json()
    market_id = market["id"]

    print("Created Market ID:", market_id)

    # 4. Get Created Market
    response = session.get(
        f"{BASE_URL}/locations/{market_id}"
    )

    check(response.status_code == 200, "Get Created Market")
    check(
        response.json()["area_id"] == area_id,
        "Market linked to correct Area"
    )

    # 5. Get Complete Market Details
    response = session.get(
        f"{BASE_URL}/locations/{market_id}/details"
    )

    check(response.status_code == 200, "Get Complete Market Details")

    details = response.json()

    check(
        details["area"]["id"] == area_id,
        "Market details show correct Area"
    )

    # 6. Update Market
    update_data = {
        "main_location_id": main_id,
        "area_id": area_id,
        "location_name": unique_name + " Updated",
        "address": f"Updated Testing Address, {city}",
        "city": city,
        "market_type": "Weekly",
        "opening_days": ["Tuesday", "Saturday"],
        "layout_type": "CURVE",
        "planned_opening_date": None,
        "actual_opening_date": None
    }

    response = session.put(
        f"{BASE_URL}/locations/{market_id}",
        json=update_data
    )

    check(
        response.status_code == 200,
        f"Update Market (HTTP {response.status_code}): {response.text}"
    )

    check(
        response.json()["layout_type"] == "CURVE",
        "Market layout updated"
    )

    # 7. Wrong Main Location validation
    other_main_locations = [
        item for item in active_main_locations
        if item["id"] != main_id
    ]

    if other_main_locations:

        wrong_data = {
            **market_data,
            "main_location_id": other_main_locations[0]["id"],
            "location_name": f"ZZ Invalid Test {int(time.time())}"
        }

        response = session.post(
            f"{BASE_URL}/locations/",
            json=wrong_data
        )

        check(
            response.status_code == 400,
            "Wrong Main Location and Area combination rejected"
        )

    else:
        print(
            "SKIP: Wrong hierarchy test needs another active Main Location."
        )

    # 8. Day-wise summary
    response = session.get(
        f"{BASE_URL}/locations/days/summary",
        params={"city": city}
    )

    check(response.status_code == 200, "Day-wise Market Summary")

    # 9. Day-wise market list
    response = session.get(
        f"{BASE_URL}/locations/day/Tuesday",
        params={"city": city}
    )

    check(response.status_code == 200, "Tuesday Market List")

    print("\n===== ALL AVAILABLE TESTS COMPLETED =====")
    print("Temporary Market ID:", market_id)
    print("NOTE: Temporary test Market has NOT been deleted.")


if __name__ == "__main__":
    main()
