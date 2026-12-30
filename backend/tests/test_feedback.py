"""Automated tests for order reviews, food ratings, and AI chat feedback."""

from app.utils.constants import OrderStatus


def test_order_and_ai_feedback_workflow(client, customer_headers, admin_headers):
    # Create an order
    menu = client.get("/api/v1/menu?available_only=true").json()
    dish = next(item for item in menu if (item.get("stock_quantity") or 0) >= 2)
    created = client.post(
        "/api/v1/orders",
        json={"items": [{"menu_item_id": dish["id"], "quantity": 1}], "order_type": "takeaway"},
        headers=customer_headers,
    )
    assert created.status_code == 201
    order = created.json()

    # Cannot review before Completed
    early = client.post(
        f"/api/v1/orders/{order['order_number']}/feedback",
        json={"rating": 5, "comment": "Too early"},
        headers=customer_headers,
    )
    assert early.status_code == 409

    # Advance strictly Pending -> Preparing -> Ready -> Completed
    for next_status in [OrderStatus.PREPARING.value, OrderStatus.READY.value, OrderStatus.COMPLETED.value]:
        upd = client.patch(
            f"/api/v1/orders/{order['id']}/status",
            json={"status": next_status},
            headers=admin_headers,
        )
        assert upd.status_code == 200

    # Valid review with food rating
    rv = client.post(
        f"/api/v1/orders/{order['order_number']}/feedback",
        json={
            "rating": 5,
            "comment": "Crispy and fresh!",
            "food_ratings": [{"menu_item_id": dish["id"], "name": dish["name"], "rating": 5}],
        },
        headers=customer_headers,
    )
    assert rv.status_code == 201
    assert rv.json()["rating"] == 5

    # Duplicate review blocked
    dup = client.post(
        f"/api/v1/orders/{order['order_number']}/feedback",
        json={"rating": 4},
        headers=customer_headers,
    )
    assert dup.status_code == 409

    # AI chat feedback
    ai_fb = client.post(
        "/api/v1/agent/feedback",
        json={
            "session_id": "test-ai-session",
            "helpful": True,
            "message_snippet": "Here is your verified meal under Rs. 1,500.",
            "comment": "Quick and clear!",
        },
        headers=customer_headers,
    )
    assert ai_fb.status_code == 201

    # Customer cannot view admin summary
    assert client.get("/api/v1/admin/feedback", headers=customer_headers).status_code == 403

    # Admin gets aggregated summary
    adm = client.get("/api/v1/admin/feedback", headers=admin_headers)
    assert adm.status_code == 200
    body = adm.json()
    assert body["total_order_reviews"] >= 1
    assert body["ai_total_feedback"] >= 1
    assert body["avg_order_rating"] >= 1.0
