"""Shared by the API tests. They need a running server on port 8003."""
import os
import time
from contextlib import contextmanager

import pytest
import requests

BASE_URL = "http://127.0.0.1:8003"
TIMEOUT = 15
SUB_ADMIN_PASSWORD = "zz-test-password"


def login(username, password):
    response = requests.post(
        f"{BASE_URL}/auth/login",
        json={"username": username, "password": password},
        timeout=TIMEOUT
    )
    assert response.status_code == 200, response.text
    return {"Authorization": f"Bearer {response.json()['access_token']}"}


def admin_login():
    username = os.getenv("MAIN_ADMIN_USERNAME")
    password = os.getenv("MAIN_ADMIN_PASSWORD")

    if not username or not password:
        pytest.fail("Set MAIN_ADMIN_USERNAME and MAIN_ADMIN_PASSWORD")

    return login(username, password)


def _find_or_create(headers, path, field, body):
    items = requests.get(
        BASE_URL + path, headers=headers, timeout=TIMEOUT
    ).json()

    for item in items:
        if item[field] == body[field]:
            if not item["is_active"]:
                requests.patch(
                    f"{BASE_URL}{path}{item['id']}/status",
                    json={"is_active": True}, headers=headers, timeout=TIMEOUT
                ).raise_for_status()
            return item["id"]

    response = requests.post(
        BASE_URL + path, json=body, headers=headers, timeout=TIMEOUT
    )
    assert response.status_code == 201, response.text
    return response.json()["id"]


def get_test_area_id(headers):
    """One shared Area in Pune, reused by every test."""
    main_id = _find_or_create(
        headers, "/main-locations/", "name",
        {"name": "ZZ Shared Test Main", "city": "Pune"}
    )
    return _find_or_create(
        headers, "/areas/", "area_name",
        {
            "main_location_id": main_id,
            "area_name": "ZZ Shared Test Area", "city": "Pune"
        }
    )


@contextmanager
def sub_admin(admin_headers):
    """A temporary Sub Admin, deactivated at the end."""
    username = f"zz_{time.time_ns()}"

    request = requests.post(
        f"{BASE_URL}/subadmins/register",
        json={
            "name": "ZZ Test Sub Admin", "username": username,
            "password": SUB_ADMIN_PASSWORD
        },
        timeout=TIMEOUT
    )
    assert request.status_code == 201, request.text

    approved = requests.patch(
        f"{BASE_URL}/subadmins/requests/{request.json()['id']}/approve",
        headers=admin_headers, timeout=TIMEOUT
    )
    assert approved.status_code == 200, approved.text
    user_id = approved.json()["id"]

    try:
        yield {
            "id": user_id, "username": username,
            "headers": login(username, SUB_ADMIN_PASSWORD)
        }
    finally:
        requests.patch(
            f"{BASE_URL}/subadmins/{user_id}/status",
            json={"is_active": False}, headers=admin_headers, timeout=TIMEOUT
        )
