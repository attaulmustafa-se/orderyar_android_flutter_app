"""Tests for Categories and Menu Management REST APIs."""


def test_get_categories_and_menu_public(client) -> None:
    cat_res = client.get("/api/v1/categories")
    assert cat_res.status_code == 200
    categories = cat_res.json()
    assert len(categories) == 7

    menu_res = client.get("/api/v1/menu")
    assert menu_res.status_code == 200
    items = menu_res.json()
    assert len(items) == 18
    assert items[0]["category_name"] is not None
    assert items[0]["stock_quantity"] is not None

    # Filter available only excludes Mutton Karahi (Half)
    avail = client.get("/api/v1/menu", params={"available_only": True}).json()
    assert len(avail) == 17

    # Search
    search = client.get("/api/v1/menu", params={"search": "biryani"}).json()
    assert any("Biryani" in item["name"] for item in search)

    # Max price filter
    budget = client.get("/api/v1/menu", params={"max_price": 250}).json()
    assert all(item["price"] <= 250 for item in budget)


def test_admin_menu_crud_and_customer_rbac(client, admin_headers, customer_headers) -> None:
    cat_id = client.get("/api/v1/categories").json()[0]["id"]
    payload = {
        "name": "Afghani Boti Skewers",
        "description": "Mildly spiced charcoal skewers finished with butter.",
        "category_id": cat_id,
        "price": 850.0,
        "is_available": True,
        "image_url": "https://example.com/afghani-boti.jpg",
        "tags": ["bbq", "mild"],
        "prep_time_minutes": 20,
        "initial_stock": 14,
        "low_stock_threshold": 4,
        "unit": "plate",
    }

    # Unauthenticated & customer cannot create menu items
    assert client.post("/api/v1/menu", json=payload).status_code == 401
    assert client.post("/api/v1/menu", json=payload, headers=customer_headers).status_code == 403

    # Admin creates item (also initializes inventory)
    created = client.post("/api/v1/menu", json=payload, headers=admin_headers)
    assert created.status_code == 201
    item = created.json()
    item_id = item["id"]
    assert item["stock_quantity"] == 14

    # Get individual item
    single = client.get(f"/api/v1/menu/{item_id}")
    assert single.status_code == 200
    assert single.json()["price"] == 850.0

    # Customer cannot update, toggle, or delete
    assert client.patch(f"/api/v1/menu/{item_id}", json={"price": 1.0}, headers=customer_headers).status_code == 403
    assert client.patch(f"/api/v1/menu/{item_id}/availability", headers=customer_headers).status_code == 403
    assert client.delete(f"/api/v1/menu/{item_id}", headers=customer_headers).status_code == 403

    # Admin updates price
    updated = client.patch(f"/api/v1/menu/{item_id}", json={"price": 920.0}, headers=admin_headers)
    assert updated.status_code == 200
    assert updated.json()["price"] == 920.0

    # Admin toggles availability (flip without body)
    flipped = client.patch(f"/api/v1/menu/{item_id}/availability", headers=admin_headers)
    assert flipped.status_code == 200
    assert flipped.json()["is_available"] is False

    # Admin sets availability explicitly
    re_enabled = client.patch(
        f"/api/v1/menu/{item_id}/availability",
        json={"is_available": True},
        headers=admin_headers,
    )
    assert re_enabled.status_code == 200
    assert re_enabled.json()["is_available"] is True

    # Admin deletes item
    deleted = client.delete(f"/api/v1/menu/{item_id}", headers=admin_headers)
    assert deleted.status_code == 200
    assert client.get(f"/api/v1/menu/{item_id}").status_code == 404
