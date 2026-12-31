
import io
import time
import requests
import pytest
from PIL import Image

BASE_URL = "http://127.0.0.1:8003"


@pytest.fixture
def admin_headers():
    import os

    username = os.getenv("MAIN_ADMIN_USERNAME")
    password = os.getenv("MAIN_ADMIN_PASSWORD")

    assert username and password, "Set admin credentials as environment variables"

    response = requests.post(
        f"{BASE_URL}/auth/login",
        json={
            "username": username,
            "password": password
        }
    )

    assert response.status_code == 200, response.text

    token = response.json()["access_token"]

    return {"Authorization": f"Bearer {token}"}


@pytest.fixture
def customer(admin_headers):
    mobile = "9" + str(time.time_ns())[-9:]

    response = requests.post(
        f"{BASE_URL}/customers/",
        headers=admin_headers,
        json={
            "name": "Photo Test Customer",
            "mobile": mobile,
            "address": "Test Address",
            "product_type": "Vegetables",
            "aadhaar_last4": "1234"
        }
    )

    assert response.status_code == 201, response.text
    return response.json()


def create_png():
    image = Image.new("RGB", (100, 100), "red")
    buffer = io.BytesIO()
    image.save(buffer, format="PNG")
    return buffer.getvalue()


def create_jpeg():
    image = Image.new("RGB", (100, 100), "blue")
    buffer = io.BytesIO()
    image.save(buffer, format="JPEG")
    return buffer.getvalue()


def test_upload_png(admin_headers, customer):
    response = requests.post(
        f"{BASE_URL}/customers/{customer['id']}/photo",
        headers=admin_headers,
        files={
            "photo": ("test.png", create_png(), "image/png")
        }
    )

    assert response.status_code == 200, response.text
    assert response.json()["file_type"] == "image/png"


def test_upload_jpeg(admin_headers, customer):
    response = requests.post(
        f"{BASE_URL}/customers/{customer['id']}/photo",
        headers=admin_headers,
        files={
            "photo": ("test.jpg", create_jpeg(), "image/jpeg")
        }
    )

    assert response.status_code == 200, response.text


def test_view_uploaded_photo(admin_headers, customer):
    requests.post(
        f"{BASE_URL}/customers/{customer['id']}/photo",
        headers=admin_headers,
        files={
            "photo": ("test.png", create_png(), "image/png")
        }
    )

    response = requests.get(
        f"{BASE_URL}/customers/{customer['id']}/photo",
        headers=admin_headers
    )

    assert response.status_code == 200
    assert response.headers["content-type"] == "image/png"
    assert response.content.startswith(b"\x89PNG")


def test_replace_photo(admin_headers, customer):
    first = requests.post(
        f"{BASE_URL}/customers/{customer['id']}/photo",
        headers=admin_headers,
        files={
            "photo": ("first.png", create_png(), "image/png")
        }
    )
    assert first.status_code == 200

    second = requests.post(
        f"{BASE_URL}/customers/{customer['id']}/photo",
        headers=admin_headers,
        files={
            "photo": ("second.jpg", create_jpeg(), "image/jpeg")
        }
    )

    assert second.status_code == 200

    view = requests.get(
        f"{BASE_URL}/customers/{customer['id']}/photo",
        headers=admin_headers
    )

    assert view.status_code == 200
    assert view.headers["content-type"] == "image/jpeg"


def test_invalid_file_rejected(admin_headers, customer):
    response = requests.post(
        f"{BASE_URL}/customers/{customer['id']}/photo",
        headers=admin_headers,
        files={
            "photo": ("test.txt", b"This is not an image", "text/plain")
        }
    )

    assert response.status_code == 415


def test_wrong_content_type_rejected(admin_headers, customer):
    response = requests.post(
        f"{BASE_URL}/customers/{customer['id']}/photo",
        headers=admin_headers,
        files={
            "photo": ("test.png", create_png(), "image/jpeg")
        }
    )

    assert response.status_code == 415


def test_empty_file_rejected(admin_headers, customer):
    response = requests.post(
        f"{BASE_URL}/customers/{customer['id']}/photo",
        headers=admin_headers,
        files={
            "photo": ("empty.png", b"", "image/png")
        }
    )

    assert response.status_code == 400


def test_photo_not_found(admin_headers, customer):
    response = requests.get(
        f"{BASE_URL}/customers/{customer['id']}/photo",
        headers=admin_headers
    )

    assert response.status_code == 404


def test_delete_photo(admin_headers, customer):
    upload = requests.post(
        f"{BASE_URL}/customers/{customer['id']}/photo",
        headers=admin_headers,
        files={
            "photo": ("test.png", create_png(), "image/png")
        }
    )
    assert upload.status_code == 200

    delete = requests.delete(
        f"{BASE_URL}/customers/{customer['id']}/photo",
        headers=admin_headers
    )

    assert delete.status_code == 200

    view = requests.get(
        f"{BASE_URL}/customers/{customer['id']}/photo",
        headers=admin_headers
    )

    assert view.status_code == 404


def test_delete_photo_without_photo(admin_headers, customer):
    response = requests.delete(
        f"{BASE_URL}/customers/{customer['id']}/photo",
        headers=admin_headers
    )

    assert response.status_code == 404


def test_unknown_customer_photo(admin_headers):
    response = requests.get(
        f"{BASE_URL}/customers/99999999/photo",
        headers=admin_headers
    )

    assert response.status_code == 404


def test_photo_requires_login(customer):
    response = requests.get(
        f"{BASE_URL}/customers/{customer['id']}/photo"
    )

    assert response.status_code in (401, 403)

