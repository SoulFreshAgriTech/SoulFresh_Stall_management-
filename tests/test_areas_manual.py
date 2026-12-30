import requests
import uuid

from tests.helpers import admin_login

BASE_URL = "http://127.0.0.1:8003"


def check(name, response, expected=(200, 201)):
    print(name, response.status_code)
    assert response.status_code in expected, f"{name}: {response.text}"
    return response.json()


def test_area_apis():
    headers = admin_login()

    unique_name = f"Testing Area {uuid.uuid4().hex[:6]}"

    # 0. CREATE MAIN LOCATION (every Area needs one)
    response = requests.post(
        f"{BASE_URL}/main-locations/",
        json={"name": f"Main for {unique_name}", "city": "Pune"},
        headers=headers
    )
    main_location = check("0. CREATE MAIN LOCATION", response, (201,))


    # 1. CREATE AREA
    payload = {
        "main_location_id": main_location["id"],
        "area_name": unique_name,
        "city": "Pune",
        "state": "Maharashtra",
        "description": "Area created for API testing"
    }

    response = requests.post(
        f"{BASE_URL}/areas/",
        json=payload,
        headers=headers
    )

    created = check("1. CREATE AREA", response, (200, 201))
    area_id = created.get("id")

    assert area_id, "Area ID not found in create response"

    print("Created Area ID:", area_id)


    # 2. GET ALL AREAS
    response = requests.get(
        f"{BASE_URL}/areas/",
        headers=headers
    )
    check("2. GET ALL AREAS", response)


    # 3. GET AREA BY ID
    response = requests.get(
        f"{BASE_URL}/areas/{area_id}",
        headers=headers
    )
    check("3. GET AREA BY ID", response)


    # 4. UPDATE AREA
    update_payload = {
        "area_name": f"{unique_name} Updated",
        "city": "Pune",
        "state": "Maharashtra",
        "description": "Updated through API testing"
    }

    response = requests.put(
        f"{BASE_URL}/areas/{area_id}",
        json=update_payload,
        headers=headers
    )
    check("4. UPDATE AREA", response)


    # 5. DEACTIVATE AREA
    response = requests.patch(
        f"{BASE_URL}/areas/{area_id}/status",
        json={"is_active": False},
        headers=headers
    )
    check("5. DEACTIVATE AREA", response)


    # 6. ACTIVATE AREA AGAIN
    response = requests.patch(
        f"{BASE_URL}/areas/{area_id}/status",
        json={"is_active": True},
        headers=headers
    )
    check("6. ACTIVATE AREA", response)


    # 7. VERIFY FINAL AREA
    response = requests.get(
        f"{BASE_URL}/areas/{area_id}",
        headers=headers
    )
    check("7. VERIFY FINAL AREA", response)

    print("\n================================")
    print("ALL AREA API TESTS COMPLETED")
    print("Area ID:", area_id)
    print("Area Name:", unique_name)
    print("================================")
