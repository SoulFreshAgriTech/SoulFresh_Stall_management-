import os
import time
import requests
import pytest

from dotenv import load_dotenv

# Backend folder मधील .env load करणे
BASE_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ENV_PATH = os.path.join(BASE_DIR, ".env")

load_dotenv(ENV_PATH)

BASE_URL = "http://127.0.0.1:8003"

MAIN_ADMIN_USERNAME = os.getenv("MAIN_ADMIN_USERNAME")
MAIN_ADMIN_PASSWORD = os.getenv("MAIN_ADMIN_PASSWORD")

SUB_ADMIN_USERNAME = os.getenv("SUB_ADMIN_USERNAME")
SUB_ADMIN_PASSWORD = os.getenv("SUB_ADMIN_PASSWORD")


def login(username, password):
    """Login करून JWT access token मिळवणे."""

    response = requests.post(
        f"{BASE_URL}/auth/login",
        json={
            "username": username,
            "password": password
        }
    )

    assert response.status_code == 200, (
        f"Login failed: {response.status_code} - {response.text}"
    )

    return response.json()["access_token"]


def test_main_admin_and_subadmin_permissions():

    # Credentials environment variables मधून घेणे
    assert all([
        MAIN_ADMIN_USERNAME,
        MAIN_ADMIN_PASSWORD,
        SUB_ADMIN_USERNAME,
        SUB_ADMIN_PASSWORD
    ]), "Please set all four login environment variables."

    # 1. Login both users
    admin_token = login(
        MAIN_ADMIN_USERNAME,
        MAIN_ADMIN_PASSWORD
    )

    subadmin_token = login(
        SUB_ADMIN_USERNAME,
        SUB_ADMIN_PASSWORD
    )

    admin_headers = {
        "Authorization": f"Bearer {admin_token}"
    }

    subadmin_headers = {
        "Authorization": f"Bearer {subadmin_token}"
    }

    # Unique location name
    unique_id = str(int(time.time()))

    # 2. MAIN ADMIN - CREATE LOCATION
    location_response = requests.post(
        f"{BASE_URL}/locations/",
        headers=admin_headers,
        json={
            "location_name": f"Test Market {unique_id}",
            "address": "Pune Test Address",
            "city": "Pune"
        }
    )

    assert location_response.status_code == 201, (
        f"Create location failed: {location_response.text}"
    )

    location_id = location_response.json()["id"]

    # 3. MAIN ADMIN - GET LOCATIONS
    response = requests.get(
        f"{BASE_URL}/locations/",
        headers=admin_headers
    )
    assert response.status_code == 200

    # 4. MAIN ADMIN - UPDATE LOCATION
    response = requests.put(
        f"{BASE_URL}/locations/{location_id}",
        headers=admin_headers,
        json={
            "location_name": f"Updated Market {unique_id}",
            "address": "Updated Pune Address",
            "city": "Pune"
        }
    )
    assert response.status_code == 200

    # 5. MAIN ADMIN - CREATE STALL
    stall_response = requests.post(
        f"{BASE_URL}/stalls/",
        headers=admin_headers,
        json={
            "location_id": location_id,
            "stall_number": f"T-{unique_id}",
            "stall_size": "10x10",
            "category": "Vegetables",
            "total_table_count": 5
        }
    )

    assert stall_response.status_code == 201, (
        f"Create stall failed: {stall_response.text}"
    )

    stall_id = stall_response.json()["id"]

    # 6. MAIN ADMIN - GET STALLS
    response = requests.get(
        f"{BASE_URL}/stalls/",
        headers=admin_headers
    )
    assert response.status_code == 200

    # 7. MAIN ADMIN - UPDATE STALL
    response = requests.put(
        f"{BASE_URL}/stalls/{stall_id}",
        headers=admin_headers,
        json={
            "stall_number": f"TU-{unique_id}",
            "stall_size": "12x10",
            "category": "Fruits",
            "total_table_count": 6
        }
    )
    assert response.status_code == 200

    # 8. MAIN ADMIN - UPDATE STALL STATUS
    response = requests.patch(
        f"{BASE_URL}/stalls/{stall_id}/status",
        headers=admin_headers,
        json={"is_active": False}
    )
    assert response.status_code == 200

    # 9. MAIN ADMIN - UPDATE LOCATION STATUS
    response = requests.patch(
        f"{BASE_URL}/locations/{location_id}/status",
        headers=admin_headers,
        json={"is_active": False}
    )
    assert response.status_code == 200

    # 10. MAIN ADMIN - GET SUBADMINS
    response = requests.get(
        f"{BASE_URL}/subadmins/",
        headers=admin_headers
    )
    assert response.status_code == 200

    print("\nMAIN ADMIN TESTS PASSED")

    # ------------------------------------------------
    # SUB-ADMIN TESTING
    # ------------------------------------------------

    # 11. SUBADMIN - GET LOCATIONS
    response = requests.get(
        f"{BASE_URL}/locations/",
        headers=subadmin_headers
    )
    assert response.status_code == 200

    # 12. SUBADMIN - GET SINGLE LOCATION
    response = requests.get(
        f"{BASE_URL}/locations/{location_id}",
        headers=subadmin_headers
    )
    assert response.status_code == 200

    # 13. SUBADMIN - CREATE LOCATION (BLOCKED)
    response = requests.post(
        f"{BASE_URL}/locations/",
        headers=subadmin_headers,
        json={
            "location_name": "Unauthorized Market",
            "address": "Test Address",
            "city": "Pune"
        }
    )
    assert response.status_code == 403

    # 14. SUBADMIN - UPDATE LOCATION (BLOCKED)
    response = requests.put(
        f"{BASE_URL}/locations/{location_id}",
        headers=subadmin_headers,
        json={
            "location_name": "Unauthorized Update",
            "address": "Test Address",
            "city": "Pune"
        }
    )
    assert response.status_code == 403

    # 15. SUBADMIN - GET STALLS
    response = requests.get(
        f"{BASE_URL}/stalls/",
        headers=subadmin_headers
    )
    assert response.status_code == 200

    # 16. SUBADMIN - GET SINGLE STALL
    response = requests.get(
        f"{BASE_URL}/stalls/{stall_id}",
        headers=subadmin_headers
    )
    assert response.status_code == 200

    # 17. SUBADMIN - CREATE STALL (BLOCKED)
    response = requests.post(
        f"{BASE_URL}/stalls/",
        headers=subadmin_headers,
        json={
            "location_id": location_id,
            "stall_number": "UNAUTHORIZED-1",
            "stall_size": "10x10",
            "category": "Other",
            "total_table_count": 2
        }
    )
    assert response.status_code == 403

    # 18. SUBADMIN - UPDATE STALL (BLOCKED)
    response = requests.put(
        f"{BASE_URL}/stalls/{stall_id}",
        headers=subadmin_headers,
        json={
            "stall_number": "UNAUTHORIZED-2",
            "stall_size": "10x10",
            "category": "Other",
            "total_table_count": 2
        }
    )
    assert response.status_code == 403

    # 19. SUBADMIN - GET SUBADMINS (BLOCKED)
    response = requests.get(
        f"{BASE_URL}/subadmins/",
        headers=subadmin_headers
    )
    assert response.status_code == 403

    print("SUB-ADMIN TESTS PASSED")
    print("ALL ROLE PERMISSION TESTS PASSED")
