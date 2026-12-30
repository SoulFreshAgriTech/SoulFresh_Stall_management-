
import requests

from tests.helpers import admin_login

BASE_URL = "http://127.0.0.1:8003"

def test_main_location_apis():
    headers = admin_login()

    # 1. Get all Main Locations
    response = requests.get(
        f"{BASE_URL}/main-locations/",
        headers=headers
    )
    print("GET ALL:", response.status_code, response.text)
    assert response.status_code == 200

    # 2. Create Main Location
    payload = {
        "name": "Testing Main Location",
        "city": "Pune",
        "state": "Maharashtra",
        "description": "Temporary API testing"
    }

    response = requests.post(
        f"{BASE_URL}/main-locations/",
        json=payload,
        headers=headers
    )
    print("CREATE:", response.status_code, response.text)

    # Existing duplicate is acceptable for repeat testing.
    if response.status_code == 409:
        existing = requests.get(
            f"{BASE_URL}/main-locations/",
            headers=headers
        )
        item = next(
            x for x in existing.json()
            if x["name"] == payload["name"]
        )
        main_id = item["id"]
    else:
        assert response.status_code == 201
        main_id = response.json()["id"]

    # 3. Get single Main Location
    response = requests.get(
        f"{BASE_URL}/main-locations/{main_id}",
        headers=headers
    )
    print("GET SINGLE:", response.status_code)
    assert response.status_code == 200

    # 4. Update Main Location
    response = requests.put(
        f"{BASE_URL}/main-locations/{main_id}",
        json={"description": "Updated testing description"},
        headers=headers
    )
    print("UPDATE:", response.status_code)
    assert response.status_code == 200

    # 5. Get Areas under Main Location
    response = requests.get(
        f"{BASE_URL}/main-locations/{main_id}/areas",
        headers=headers
    )
    print("GET AREAS:", response.status_code, response.text)
    assert response.status_code == 200

    print("\nMAIN LOCATION API TESTS PASSED")

