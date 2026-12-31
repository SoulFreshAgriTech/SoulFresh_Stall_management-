import requests

from tests.helpers import admin_login

BASE_URL = "http://127.0.0.1:8003"


def test_day_wise_markets():
    headers = admin_login()

    # TEST 1: WEEK SUMMARY
    print("\nTEST 1: WEEK SUMMARY")

    response = requests.get(
        f"{BASE_URL}/locations/days/summary",
        headers=headers
    )

    print("Status:", response.status_code)
    print(response.json())

    assert response.status_code == 200

    data = response.json()

    assert len(data["days"]) == 7

    print("PASS: Seven days received")


    # TEST 2: WEDNESDAY MARKETS
    print("\nTEST 2: WEDNESDAY MARKETS")

    response = requests.get(
        f"{BASE_URL}/locations/day/Wednesday",
        headers=headers
    )

    print("Status:", response.status_code)
    print(response.json())

    assert response.status_code == 200

    data = response.json()

    assert data["day"] == "Wednesday"

    print("PASS: Wednesday markets received")


    # TEST 3: INVALID DAY
    print("\nTEST 3: INVALID DAY")

    response = requests.get(
        f"{BASE_URL}/locations/day/InvalidDay",
        headers=headers
    )

    print("Status:", response.status_code)

    assert response.status_code == 400

    print("PASS: Invalid day rejected")


    # TEST 4: MARKET DETAILS
    print("\nTEST 4: MARKET DETAILS")

    if data.get("markets"):

        market_id = data["markets"][0]["id"]

        response = requests.get(
            f"{BASE_URL}/locations/{market_id}/details",
            headers=headers
        )

        print("Status:", response.status_code)
        print(response.json())

        assert response.status_code == 200

        print("PASS: Market details received")

    else:
        print("SKIPPED: No Wednesday markets found")


    print("\nALL DAY-WISE TESTS COMPLETED")
