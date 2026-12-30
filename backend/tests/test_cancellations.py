"""Automated tests for admin-controlled order cancellations and exactly-once stock restoration."""

from concurrent.futures import ThreadPoolExecutor

from app.repositories import inventory_repo, menu_repo


def _get_item(api_db, name: str):
    item = menu_repo.get_menu_with_inventory(search=name, db=api_db)
    return next(i for i in item if i["name"] == name)


def _create_order(client, headers, item_id: str, qty: int = 2):
    resp = client.post(
        "/api/v1/orders",
        json={"items": [{"menu_item_id": item_id, "quantity": qty}], "order_type": "takeaway"},
        headers=headers,
    )
    assert resp.status_code == 201, resp.text
    return resp.json()


def test_cancellation_request_approve_restores_stock_once(client, api_db, admin_headers, customer_headers):
    burger = _get_item(api_db, "Crispy Zinger Burger")
    item_id = str(burger["_id"])
    initial_stock = int(inventory_repo.get_inventory_by_menu_item(item_id, db=api_db)["stock_quantity"])

    order = _create_order(client, customer_headers, item_id, qty=2)
    after_order_stock = int(inventory_repo.get_inventory_by_menu_item(item_id, db=api_db)["stock_quantity"])
    assert after_order_stock == initial_stock - 2

    # Customer submits cancellation request (does NOT cancel immediately)
    req_resp = client.post(
        f"/api/v1/orders/{order['order_number']}/cancellation-request",
        json={"reason": "Changed my mind", "custom_reason": "Ordering later"},
        headers=customer_headers,
    )
    assert req_resp.status_code == 201, req_resp.text
    req_id = req_resp.json()["id"]
    assert req_resp.json()["status"] == "Pending Approval"

    # Order is still Pending
    check_order = client.get(f"/api/v1/orders/{order['order_number']}", headers=customer_headers)
    assert check_order.json()["status"] == "Pending"
    assert check_order.json()["cancellation_status"] == "Pending Approval"

    # Duplicate pending request blocked
    dup = client.post(
        f"/api/v1/orders/{order['order_number']}/cancellation-request",
        json={"reason": "Ordered by mistake"},
        headers=customer_headers,
    )
    assert dup.status_code == 409

    # Customer cannot approve own request
    forbid = client.patch(
        f"/api/v1/admin/cancellations/{req_id}/approve",
        json={"note": "self approve"},
        headers=customer_headers,
    )
    assert forbid.status_code == 403

    # Direct status patch to Cancelled is blocked
    direct = client.patch(
        f"/api/v1/orders/{order['id']}/status",
        json={"status": "Cancelled"},
        headers=admin_headers,
    )
    assert direct.status_code == 409

    # Concurrent admin approval attempts: exactly ONE succeeds and restores stock ONCE
    def _approve(_):
        return client.patch(
            f"/api/v1/admin/cancellations/{req_id}/approve",
            json={"note": "Approved cleanly"},
            headers=admin_headers,
        ).status_code

    with ThreadPoolExecutor(max_workers=2) as pool:
        codes = sorted(pool.map(_approve, [1, 2]))
    assert codes == [200, 409]

    restored_stock = int(inventory_repo.get_inventory_by_menu_item(item_id, db=api_db)["stock_quantity"])
    assert restored_stock == initial_stock

    final_order = client.get(f"/api/v1/orders/{order['order_number']}", headers=customer_headers).json()
    assert final_order["status"] == "Cancelled"
    assert final_order["cancellation_status"] == "Approved"

    # Already cancelled order cannot be cancelled again
    again = client.post(
        f"/api/v1/orders/{order['order_number']}/cancellation-request",
        json={"reason": "Again"},
        headers=customer_headers,
    )
    assert again.status_code == 409


def test_cancellation_reject_preserves_order_and_blocks_completed(
    client, api_db, admin_headers, customer_headers, second_customer_headers
):
    biryani = _get_item(api_db, "Special Chicken Biryani")
    order = _create_order(client, customer_headers, str(biryani["_id"]), qty=1)

    # Another customer cannot request cancellation
    other_req = client.post(
        f"/api/v1/orders/{order['order_number']}/cancellation-request",
        json={"reason": "Sneaky"},
        headers=second_customer_headers,
    )
    assert other_req.status_code == 403

    req_resp = client.post(
        f"/api/v1/orders/{order['order_number']}/cancellation-request",
        json={"reason": "Taking too long"},
        headers=customer_headers,
    )
    req_id = req_resp.json()["id"]

    rej = client.patch(
        f"/api/v1/admin/cancellations/{req_id}/reject",
        json={"note": "Kitchen already cooking"},
        headers=admin_headers,
    )
    assert rej.status_code == 200
    assert rej.json()["status"] == "Rejected"

    refreshed = client.get(f"/api/v1/orders/{order['order_number']}", headers=customer_headers).json()
    assert refreshed["status"] == "Pending"
    assert refreshed["cancellation_status"] == "Rejected"

    # Advance to Completed -> cancellation request must be rejected
    for nxt in ("Preparing", "Ready", "Completed"):
        r = client.patch(f"/api/v1/orders/{order['id']}/status", json={"status": nxt}, headers=admin_headers)
        assert r.status_code == 200

    blocked = client.post(
        f"/api/v1/orders/{order['order_number']}/cancellation-request",
        json={"reason": "Changed my mind"},
        headers=customer_headers,
    )
    assert blocked.status_code == 409
