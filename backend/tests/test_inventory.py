"""Tests for Inventory REST APIs (/api/v1/inventory)."""


def test_inventory_rbac_and_low_stock_listing(client, admin_headers, customer_headers) -> None:
    assert client.get("/api/v1/inventory").status_code == 401
    assert client.get("/api/v1/inventory", headers=customer_headers).status_code == 403

    res = client.get("/api/v1/inventory", headers=admin_headers)
    assert res.status_code == 200
    records = res.json()
    assert len(records) == 18

    low = client.get("/api/v1/inventory", params={"low_stock_only": True}, headers=admin_headers)
    assert low.status_code == 200
    assert all(r["is_low_stock"] for r in low.json())


def test_update_stock_rejects_negative_and_checks_availability(
    client, admin_headers, customer_headers
) -> None:
    items = client.get("/api/v1/menu").json()
    fries = next(i for i in items if i["name"] == "Loaded Masala Fries")
    mutton = next(i for i in items if i["name"] == "Mutton Karahi (Half)")

    # Negative stock rejected by Pydantic validation (422)
    neg = client.patch(
        f"/api/v1/inventory/{fries['id']}",
        json={"stock_quantity": -3},
        headers=admin_headers,
    )
    assert neg.status_code == 422

    # Customer cannot update stock
    assert (
        client.patch(
            f"/api/v1/inventory/{fries['id']}",
            json={"stock_quantity": 20},
            headers=customer_headers,
        ).status_code
        == 403
    )

    # Admin updates stock
    upd = client.patch(
        f"/api/v1/inventory/{fries['id']}",
        json={"stock_quantity": 22, "low_stock_threshold": 6},
        headers=admin_headers,
    )
    assert upd.status_code == 200
    assert upd.json()["stock_quantity"] == 22

    # Single availability check (public)
    chk_ok = client.get(f"/api/v1/inventory/check/{fries['id']}", params={"quantity": 5})
    assert chk_ok.status_code == 200
    assert chk_ok.json()["in_stock"] is True
    assert chk_ok.json()["unit_price"] == fries["price"]

    chk_over = client.get(f"/api/v1/inventory/check/{fries['id']}", params={"quantity": 100})
    assert chk_over.status_code == 200
    assert chk_over.json()["in_stock"] is False

    # Batch availability check
    batch = client.post(
        "/api/v1/inventory/check",
        json={
            "items": [
                {"menu_item_id": fries["id"], "quantity": 2},
                {"menu_item_id": mutton["id"], "quantity": 1},
            ]
        },
    )
    assert batch.status_code == 200
    results = {r["menu_item_id"]: r for r in batch.json()}
    assert results[fries["id"]]["in_stock"] is True
    assert results[mutton["id"]]["in_stock"] is False
