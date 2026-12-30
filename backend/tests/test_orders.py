"""Tests for Orders REST APIs (/api/v1/orders)."""


def test_create_order_ignores_client_prices_and_decrements_stock(
    client, customer_headers, admin_headers
) -> None:
    items = client.get("/api/v1/menu").json()
    biryani = next(i for i in items if i["name"] == "Special Chicken Biryani")
    naan = next(i for i in items if i["name"] == "Garlic Naan")
    initial_biryani_stock = biryani["stock_quantity"]

    # Client intentionally attempts to spoof price/total to Rs. 1
    res = client.post(
        "/api/v1/orders",
        headers=customer_headers,
        json={
            "items": [
                {"menu_item_id": biryani["id"], "quantity": 2, "price": 1.0, "unit_price": 1.0},
                {"menu_item_id": naan["id"], "quantity": 1, "price": 0.0},
            ],
            "subtotal": 1.0,
            "total": 1.0,
            "payment_status": "Cash_On_Pickup",
            "source": "cart",
            "notes": "Test order",
        },
    )
    assert res.status_code == 201
    order = res.json()
    expected_subtotal = round(biryani["price"] * 2 + naan["price"] * 1, 2)
    assert order["subtotal"] == expected_subtotal
    assert order["total"] == expected_subtotal
    assert order["status"] == "Pending"

    # Stock atomically decremented
    after = client.get(f"/api/v1/inventory/check/{biryani['id']}").json()
    assert after["available_stock"] == initial_biryani_stock - 2

    # Clean check: admin sees it in list
    all_orders = client.get("/api/v1/orders", headers=admin_headers)
    assert all_orders.status_code == 200
    assert any(o["id"] == order["id"] for o in all_orders.json())


def test_partial_stock_failure_rolls_back_and_unavailable_rejected(
    client, customer_headers
) -> None:
    items = client.get("/api/v1/menu").json()
    roghni = next(i for i in items if i["name"] == "Roghni Naan")
    chai = next(i for i in items if i["name"] == "Kashmiri Pink Chai")
    mutton = next(i for i in items if i["name"] == "Mutton Karahi (Half)")

    # 1. Unavailable item rejected
    unavail = client.post(
        "/api/v1/orders",
        headers=customer_headers,
        json={"items": [{"menu_item_id": mutton["id"], "quantity": 1}]},
    )
    assert unavail.status_code == 409

    # 2. First item has stock, second item exceeds stock -> rollback first item!
    roghni_before = client.get(f"/api/v1/inventory/check/{roghni['id']}").json()["available_stock"]
    fail = client.post(
        "/api/v1/orders",
        headers=customer_headers,
        json={
            "items": [
                {"menu_item_id": roghni["id"], "quantity": 2},
                {"menu_item_id": chai["id"], "quantity": 50},
            ]
        },
    )
    assert fail.status_code == 409
    roghni_after = client.get(f"/api/v1/inventory/check/{roghni['id']}").json()["available_stock"]
    assert roghni_after == roghni_before


def test_order_authorization_and_status_lifecycle(
    client, customer_headers, second_customer_headers, admin_headers
) -> None:
    items = client.get("/api/v1/menu").json()
    drink = next(i for i in items if i["name"] == "Mint Margarita")

    created = client.post(
        "/api/v1/orders",
        headers=customer_headers,
        json={"items": [{"menu_item_id": drink["id"], "quantity": 1}]},
    ).json()
    order_id = created["id"]

    # Owner can view; another customer gets 403; admin can view
    assert client.get(f"/api/v1/orders/{order_id}", headers=customer_headers).status_code == 200
    assert client.get(f"/api/v1/orders/{created['order_number']}", headers=customer_headers).status_code == 200
    assert client.get(f"/api/v1/orders/{order_id}", headers=second_customer_headers).status_code == 403
    assert client.get(f"/api/v1/orders/{order_id}", headers=admin_headers).status_code == 200

    # Customer cannot list all restaurant orders or update status
    assert client.get("/api/v1/orders", headers=customer_headers).status_code == 403
    assert (
        client.patch(
            f"/api/v1/orders/{order_id}/status",
            json={"status": "Preparing"},
            headers=customer_headers,
        ).status_code
        == 403
    )

    # Customer /my endpoint returns only their orders
    my_orders = client.get("/api/v1/orders/my", headers=customer_headers).json()
    assert any(o["id"] == order_id for o in my_orders)
    other_my = client.get("/api/v1/orders/my", headers=second_customer_headers).json()
    assert other_my == []

    # Invalid skip transition Pending -> Completed rejected
    skip = client.patch(
        f"/api/v1/orders/{order_id}/status",
        json={"status": "Completed"},
        headers=admin_headers,
    )
    assert skip.status_code == 409

    # Valid lifecycle: Pending -> Preparing -> Ready -> Completed
    for next_status in ["Preparing", "Ready", "Completed"]:
        res = client.patch(
            f"/api/v1/orders/{order_id}/status",
            json={"status": next_status},
            headers=admin_headers,
        )
        assert res.status_code == 200
        assert res.json()["status"] == next_status

    # Terminal state cannot transition backward
    back = client.patch(
        f"/api/v1/orders/{order_id}/status",
        json={"status": "Pending"},
        headers=admin_headers,
    )
    assert back.status_code == 409
