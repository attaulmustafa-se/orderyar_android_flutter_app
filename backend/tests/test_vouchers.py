"""Automated tests for voucher validation, billing, limits, concurrency, and negative-total prevention."""

from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timedelta, timezone

from app.repositories import menu_repo


def _get_item_id(api_db, name: str) -> str:
    items = menu_repo.get_menu_with_inventory(search=name, db=api_db)
    return str(next(i for i in items if i["name"] == name)["_id"])


def test_voucher_crud_types_and_validation(client, api_db, admin_headers, customer_headers):
    burger_id = _get_item_id(api_db, "Crispy Zinger Burger")

    # Percentage voucher (seeded WELCOME10: 10%, min 800, max 300)
    val_pct = client.post(
        "/api/v1/vouchers/validate",
        json={
            "code": "welcome10",
            "items": [{"menu_item_id": burger_id, "quantity": 2}],
            "order_type": "takeaway",
        },
        headers=customer_headers,
    )
    assert val_pct.status_code == 200, val_pct.text
    body = val_pct.json()
    assert body["valid"] is True
    assert body["discount_amount"] == round(body["subtotal"] * 0.10, 2)
    assert body["total"] == round(body["subtotal"] - body["discount_amount"], 2)

    # Minimum order check fails for 1 burger (520 < 800)
    too_low = client.post(
        "/api/v1/vouchers/validate",
        json={
            "code": "WELCOME10",
            "items": [{"menu_item_id": burger_id, "quantity": 1}],
            "order_type": "takeaway",
        },
        headers=customer_headers,
    )
    assert too_low.status_code == 400

    # Free delivery fails on takeaway, succeeds on delivery
    fd_takeaway = client.post(
        "/api/v1/vouchers/validate",
        json={
            "code": "FREEDEL",
            "items": [{"menu_item_id": burger_id, "quantity": 2}],
            "order_type": "takeaway",
        },
        headers=customer_headers,
    )
    assert fd_takeaway.status_code == 400

    fd_delivery = client.post(
        "/api/v1/vouchers/validate",
        json={
            "code": "FREEDEL",
            "items": [{"menu_item_id": burger_id, "quantity": 2}],
            "order_type": "delivery",
        },
        headers=customer_headers,
    )
    assert fd_delivery.status_code == 200
    assert fd_delivery.json()["delivery_fee"] == fd_delivery.json()["discount_amount"]

    # Invalid code
    invalid = client.post(
        "/api/v1/vouchers/validate",
        json={
            "code": "NOPE999",
            "items": [{"menu_item_id": burger_id, "quantity": 2}],
            "order_type": "takeaway",
        },
        headers=customer_headers,
    )
    assert invalid.status_code == 404

    # Expired voucher rejected
    exp_resp = client.post(
        "/api/v1/admin/vouchers",
        json={
            "code": "EXPIRED50",
            "description": "Old promo",
            "discount_type": "fixed_pkr",
            "discount_value": 50,
            "expiry_date": (datetime.now(timezone.utc) - timedelta(days=1)).isoformat(),
        },
        headers=admin_headers,
    )
    assert exp_resp.status_code == 201
    exp_val = client.post(
        "/api/v1/vouchers/validate",
        json={
            "code": "EXPIRED50",
            "items": [{"menu_item_id": burger_id, "quantity": 2}],
        },
        headers=customer_headers,
    )
    assert exp_val.status_code == 400

    # Huge fixed discount NEVER creates a negative total
    huge = client.post(
        "/api/v1/admin/vouchers",
        json={
            "code": "MEGA9999",
            "description": "Huge discount cap test",
            "discount_type": "fixed_pkr",
            "discount_value": 9999,
            "min_order_amount": 100,
        },
        headers=admin_headers,
    )
    assert huge.status_code == 201
    huge_val = client.post(
        "/api/v1/vouchers/validate",
        json={
            "code": "MEGA9999",
            "items": [{"menu_item_id": burger_id, "quantity": 1}],
            "order_type": "takeaway",
        },
        headers=customer_headers,
    )
    assert huge_val.status_code == 200
    assert huge_val.json()["total"] == 0.0

    # Customer cannot create or delete vouchers
    assert (
        client.post(
            "/api/v1/admin/vouchers",
            json={"code": "HACK10", "description": "no", "discount_type": "percentage", "discount_value": 10},
            headers=customer_headers,
        ).status_code
        == 403
    )


def test_voucher_duplicate_and_concurrent_over_redemption_blocked(
    client, api_db, admin_headers, customer_headers, second_customer_headers
):
    burger_id = _get_item_id(api_db, "Crispy Zinger Burger")

    v = client.post(
        "/api/v1/admin/vouchers",
        json={
            "code": "ONCEONLY",
            "description": "Single global use",
            "discount_type": "fixed_pkr",
            "discount_value": 100,
            "min_order_amount": 100,
            "total_usage_limit": 1,
            "per_customer_limit": 1,
        },
        headers=admin_headers,
    )
    assert v.status_code == 201
    vid = v.json()["id"]

    # Race two distinct customers for the single global redemption
    def _redeem(hdrs):
        return client.post(
            "/api/v1/orders",
            json={
                "items": [{"menu_item_id": burger_id, "quantity": 1}],
                "voucher_code": "ONCEONLY",
                "order_type": "takeaway",
            },
            headers=hdrs,
        ).status_code

    with ThreadPoolExecutor(max_workers=2) as pool:
        codes = sorted(pool.map(_redeem, [customer_headers, second_customer_headers]))
    assert codes == [201, 409]

    # Used voucher cannot be deleted
    del_resp = client.delete(f"/api/v1/admin/vouchers/{vid}", headers=admin_headers)
    assert del_resp.status_code == 409
