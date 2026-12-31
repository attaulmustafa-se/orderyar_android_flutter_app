"""Tests for Admin Category CRUD and Simulated Subscription APIs."""


def test_category_crud_and_conflict_on_nonempty_delete(
    client, admin_headers, customer_headers
) -> None:
    payload = {"name": "Breakfast Specials", "description": "Halwa puri and more.", "display_order": 8}

    assert client.post("/api/v1/categories", json=payload).status_code == 401
    assert client.post("/api/v1/categories", json=payload, headers=customer_headers).status_code == 403

    created = client.post("/api/v1/categories", json=payload, headers=admin_headers)
    assert created.status_code == 201
    cat_id = created.json()["id"]

    updated = client.patch(
        f"/api/v1/categories/{cat_id}",
        json={"name": "Weekend Breakfast", "display_order": 9},
        headers=admin_headers,
    )
    assert updated.status_code == 200
    assert updated.json()["name"] == "Weekend Breakfast"

    # Non-empty seeded category cannot be deleted
    existing = client.get("/api/v1/categories").json()[0]
    assert client.delete(f"/api/v1/categories/{existing['id']}", headers=admin_headers).status_code == 409

    # Empty category deletes cleanly
    assert client.delete(f"/api/v1/categories/{cat_id}", headers=admin_headers).status_code == 200


def test_subscription_rbac_and_simulated_activation(
    client, admin_headers, customer_headers
) -> None:
    assert client.get("/api/v1/settings/plans").status_code == 401
    assert client.get("/api/v1/settings/subscription", headers=customer_headers).status_code == 403

    plans = client.get("/api/v1/settings/plans", headers=admin_headers)
    assert plans.status_code == 200
    price_map = {p["plan_tier"]: p["monthly_price_pkr"] for p in plans.json()}
    assert price_map == {"Basic": 5996.0, "Standard": 11996.0, "Premium": 23996.0}

    updated = client.patch(
        "/api/v1/settings/subscription",
        json={"plan_tier": "Premium", "status": "active"},
        headers=admin_headers,
    )
    assert updated.status_code == 200
    body = updated.json()
    assert body["plan_tier"] == "Premium"
    assert body["status"] == "active"
    assert body["monthly_price_pkr"] == 23996.0
    assert body["is_simulated"] is True

    # Restaurant settings read/update (admin only)
    assert client.get("/api/v1/settings/restaurant", headers=customer_headers).status_code == 403
    rs = client.patch(
        "/api/v1/settings/restaurant",
        json={"restaurant_name": "Orderyar Flagship — F-7"},
        headers=admin_headers,
    )
    assert rs.status_code == 200
    assert rs.json()["restaurant_name"] == "Orderyar Flagship — F-7"
    assert client.get("/api/v1/settings/restaurant", headers=admin_headers).json()["restaurant_name"] == "Orderyar Flagship — F-7"
