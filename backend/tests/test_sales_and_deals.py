"""Automated tests for item percentage sales, bulk sale API, exclusive deals, and banner item linking."""


def test_item_sale_bulk_sale_and_order_pricing(client, admin_headers, customer_headers):
    cats = client.get("/api/v1/categories").json()
    cat_id = cats[0]["id"]

    # Create two dishes
    d1 = client.post(
        "/api/v1/menu",
        json={
            "name": "Sale Test Tikka",
            "description": "Juicy tikka.",
            "category_id": cat_id,
            "price": 1000,
            "image_url": "https://images.unsplash.com/photo-1555939594-58d7cb561ad1?w=600",
            "initial_stock": 10,
            "sale_percent": 20,
        },
        headers=admin_headers,
    ).json()
    assert d1["sale_percent"] == 20
    assert d1["effective_price"] == 800.0

    d2 = client.post(
        "/api/v1/menu",
        json={
            "name": "Sale Test Drink",
            "description": "Cold drink.",
            "category_id": cat_id,
            "price": 200,
            "image_url": "https://images.unsplash.com/photo-1544145945-f90425340c7e?w=600",
            "initial_stock": 10,
        },
        headers=admin_headers,
    ).json()
    assert d2["effective_price"] == 200.0

    # Bulk-apply 25% sale on both items
    bulk = client.post(
        "/api/v1/menu/bulk-sale",
        json={"menu_item_ids": [d1["id"], d2["id"]], "sale_percent": 25},
        headers=admin_headers,
    )
    assert bulk.status_code == 200
    assert bulk.json()["updated_count"] == 2

    # Order charges the backend-authoritative 25% discounted price (750 + 150 = 900)
    ord_res = client.post(
        "/api/v1/orders",
        json={
            "order_type": "takeaway",
            "items": [
                {"menu_item_id": d1["id"], "quantity": 1},
                {"menu_item_id": d2["id"], "quantity": 1},
            ],
        },
        headers=customer_headers,
    )
    assert ord_res.status_code == 201
    assert ord_res.json()["subtotal"] == 900.0
    assert ord_res.json()["total"] == 900.0

    # Admin creates an exclusive deal pairing both items (orig 1200, deal 850)
    deal = client.post(
        "/api/v1/admin/deals",
        json={
            "title": "Tikka Combo Deal",
            "description": "Tikka + Cold Drink",
            "items": [
                {"menu_item_id": d1["id"], "quantity": 1},
                {"menu_item_id": d2["id"], "quantity": 1},
            ],
            "deal_price": 850,
            "is_active": True,
        },
        headers=admin_headers,
    )
    assert deal.status_code == 201, deal.text
    dj = deal.json()
    assert dj["original_price"] == 1200.0
    assert dj["deal_price"] == 850.0
    assert dj["savings_amount"] == 350.0

    pub_deals = client.get("/api/v1/deals").json()
    assert any(x["id"] == dj["id"] for x in pub_deals)

    # Hero banner can link straight to a specific dish
    banner = client.post(
        "/api/v1/admin/banners",
        json={
            "title": "Hot Tikka Offer",
            "image_url": "https://res.cloudinary.com/demo/image/upload/tikka.jpg",
            "target_menu_item_id": d1["id"],
            "is_active": True,
        },
        headers=admin_headers,
    )
    assert banner.status_code == 201
    assert banner.json()["target_menu_item_id"] == d1["id"]
