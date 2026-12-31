"""
Who may use which API, and passwords.

Every API in the app is checked, so a new API that forgets its login
check makes these tests fail.
"""
import re

import pytest
import requests

from tests.helpers import (
    BASE_URL,
    SUB_ADMIN_PASSWORD,
    TIMEOUT,
    admin_login,
    login,
    sub_admin
)

# These work without login.
PUBLIC = {
    ("GET", "/"),
    ("GET", "/health"),
    ("GET", "/about"),
    ("POST", "/auth/login"),
    ("POST", "/subadmins/register"),
}

# A Sub Admin must get 403 for these.
MAIN_ADMIN_ONLY = {
    ("POST", "/main-locations/"),
    ("PUT", "/main-locations/{main_location_id}"),
    ("PATCH", "/main-locations/{main_location_id}/status"),
    ("POST", "/areas/"),
    ("PUT", "/areas/{area_id}"),
    ("PATCH", "/areas/{area_id}/status"),
    ("POST", "/locations/"),
    ("PUT", "/locations/{location_id}"),
    ("PATCH", "/locations/{location_id}/status"),
    ("PATCH", "/locations/{location_id}/booking-status"),
    ("PATCH", "/locations/{location_id}/area"),
    ("POST", "/stalls/"),
    ("PUT", "/stalls/{stall_id}"),
    ("PATCH", "/stalls/{stall_id}/status"),
    ("PUT", "/locations/{location_id}/layout"),
    ("POST", "/locations/import"),
    ("POST", "/locations/import/preview"),
    ("POST", "/imports/bazaars"),
    ("GET", "/imports/bazaars/template"),
    ("GET", "/subadmins/"),
    ("GET", "/subadmins/requests"),
    ("PATCH", "/subadmins/requests/{request_id}/approve"),
    ("PATCH", "/subadmins/requests/{request_id}/reject"),
    ("PATCH", "/subadmins/{user_id}/status"),
    ("PATCH", "/subadmins/{user_id}/reset-password"),
}


def send(method, path, headers=None, **options):
    # No record has ID 0, so nothing real is touched.
    path = re.sub(r"{[^}]+}", "0", path)
    return requests.request(
        method, BASE_URL + path, headers=headers, timeout=TIMEOUT, **options
    )


@pytest.fixture(scope="module")
def every_api():
    paths = send("GET", "/openapi.json").json()["paths"]
    return {
        (method.upper(), path)
        for path, methods in paths.items() for method in methods
    }


@pytest.fixture(scope="module")
def admin():
    return admin_login()


@pytest.fixture
def sub(admin):
    with sub_admin(admin) as account:
        yield account


def test_every_private_api_needs_login(every_api):
    open_apis = [
        api for api in sorted(every_api - PUBLIC)
        if send(*api).status_code not in (401, 403)
    ]
    assert open_apis == []


def test_sub_admin_is_blocked_from_main_admin_apis(every_api, sub):
    assert MAIN_ADMIN_ONLY <= every_api

    allowed = [
        api for api in sorted(MAIN_ADMIN_ONLY)
        if send(*api, headers=sub["headers"]).status_code != 403
    ]
    assert allowed == []


def test_sub_admin_can_use_the_other_apis(every_api, sub):
    blocked = [
        api for api in sorted(every_api - PUBLIC - MAIN_ADMIN_ONLY)
        if send(*api, headers=sub["headers"]).status_code in (401, 403)
    ]
    assert blocked == []


def test_main_admin_is_never_blocked(every_api, admin):
    blocked = [
        api for api in sorted(every_api - PUBLIC)
        if send(*api, headers=admin).status_code in (401, 403)
    ]
    assert blocked == []


def test_deactivated_sub_admin_is_logged_out(admin, sub):
    path = f"/subadmins/{sub['id']}/status"
    assert send("PATCH", path, admin, json={"is_active": False}).ok
    assert send("GET", "/auth/me", sub["headers"]).status_code == 401


def test_change_own_password(sub):
    def change(current, new, headers=sub["headers"]):
        return send("POST", "/auth/change-password", headers, json={
            "current_password": current, "new_password": new
        })

    assert change("wrong-password", "new-password-1").status_code == 400
    assert change(SUB_ADMIN_PASSWORD, SUB_ADMIN_PASSWORD).status_code == 400
    assert change(SUB_ADMIN_PASSWORD, "short").status_code == 422

    changed = change(SUB_ADMIN_PASSWORD, "new-password-1")
    assert changed.status_code == 200, changed.text

    # The old login stops working, the returned token works.
    new = {"Authorization": f"Bearer {changed.json()['access_token']}"}
    assert send("GET", "/auth/me", sub["headers"]).status_code == 401
    assert send("GET", "/auth/me", new).status_code == 200

    old = {"username": sub["username"], "password": SUB_ADMIN_PASSWORD}
    assert send("POST", "/auth/login", json=old).status_code == 401
    login(sub["username"], "new-password-1")


def test_main_admin_resets_sub_admin_password(admin, sub):
    path = f"/subadmins/{sub['id']}/reset-password"
    body = {"new_password": "reset-password-1"}

    assert send("PATCH", path, admin, json=body).status_code == 200
    assert send("GET", "/auth/me", sub["headers"]).status_code == 401
    login(sub["username"], "reset-password-1")

    # Only Sub Admins can be reset this way, never a Main Admin.
    my_id = send("GET", "/auth/me", admin).json()["id"]
    path = f"/subadmins/{my_id}/reset-password"
    assert send("PATCH", path, admin, json=body).status_code == 404


def test_blank_username_is_rejected():
    body = {"name": "ZZ Test", "username": "     ", "password": "long-enough"}
    assert send("POST", "/subadmins/register", json=body).status_code == 422
