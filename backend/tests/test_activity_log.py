"""Automated tests for readable admin activity / audit logs."""

from app.core.database import get_database
from app.services import audit_service
from app.utils.constants import CollectionName


def test_activity_log_requires_admin_role(client, customer_headers):
    res = client.get("/api/v1/admin/activity", headers=customer_headers)
    assert res.status_code == 403


def test_activity_log_records_readable_events_and_filters(client, admin_headers, customer_headers):
    # Trigger menu creation + stock update + order creation
    cats = client.get("/api/v1/categories").json()
    created = client.post(
        "/api/v1/menu",
        json={
            "name": "Audit Test Roll",
            "description": "Test dish for audit log verification.",
            "category_id": cats[0]["id"],
            "price": 320,
            "image_url": "https://images.unsplash.com/photo-1599487488170-d11ec9c172f0?w=600",
            "initial_stock": 10,
        },
        headers=admin_headers,
    )
    assert created.status_code == 201
    item_id = created.json()["id"]

    stock_res = client.patch(
        f"/api/v1/inventory/{item_id}",
        json={"stock_quantity": 25},
        headers=admin_headers,
    )
    assert stock_res.status_code == 200

    # Filter by menu module
    menu_logs = client.get("/api/v1/admin/activity?module=menu&search=Audit%20Test%20Roll", headers=admin_headers)
    assert menu_logs.status_code == 200
    body = menu_logs.json()
    assert body["total"] >= 1
    assert "Added menu item 'Audit Test Roll'" in body["items"][0]["summary"]
    assert body["items"][0]["created_at"]
    assert body["items"][0]["actor_role"] == "admin"

    # Filter by inventory module
    inv_logs = client.get("/api/v1/admin/activity?module=inventory&search=Audit%20Test%20Roll", headers=admin_headers)
    assert inv_logs.status_code == 200
    assert "10 -> 25" in inv_logs.json()["items"][0]["summary"]


def test_activity_log_redacts_sensitive_keys(client, admin_headers):
    db = get_database()
    audit_service.log_event(
        module="auth",
        action="auth.test_redaction",
        summary="Redaction safety check",
        details={
            "password": "super-secret-password",
            "password_hash": "hash",
            "token": "jwt-token",
            "api_key": "secret-key",
            "safe_note": "ok",
        },
        db=db,
    )
    doc = db[CollectionName.AUDIT_LOGS.value].find_one({"action": "auth.test_redaction"})
    assert doc is not None
    assert doc["details"] == {"safe_note": "ok"}
