"""Tests for Promo Video, Saved Addresses, Favorites, Order Search, Delivery Heatmap, Notifications & AI cards."""

from app.agent import tools
from app.repositories import menu_repo, user_repo


def test_promo_video_singleton_lifecycle(client, admin_headers, customer_headers):
    assert client.get("/api/v1/promo-video").status_code == 200
    assert client.get("/api/v1/promo-video").json() is None

    # Customer cannot upsert
    payload = {
        "title": "Chef's Sizzling Karahi",
        "caption": "Freshly prepared over live flame",
        "video_url": "https://cdn.example.com/karahi.mp4",
        "is_active": True,
    }
    assert client.put("/api/v1/admin/promo-video", json=payload, headers=customer_headers).status_code == 403

    r1 = client.put("/api/v1/admin/promo-video", json=payload, headers=admin_headers)
    assert r1.status_code == 200
    pub = client.get("/api/v1/promo-video")
    assert pub.status_code == 200
    assert pub.json()["title"] == "Chef's Sizzling Karahi"

    # Replacing keeps strictly one active video
    payload["title"] = "Zinger Crunch Promo"
    r2 = client.put("/api/v1/admin/promo-video", json=payload, headers=admin_headers)
    assert r2.status_code == 200
    assert client.get("/api/v1/promo-video").json()["title"] == "Zinger Crunch Promo"

    assert client.delete("/api/v1/admin/promo-video", headers=admin_headers).status_code == 200
    assert client.get("/api/v1/promo-video").json() is None


def test_saved_addresses_and_favorites(client, api_db, customer_headers):
    item = menu_repo.get_menu_with_inventory(available_only=True, db=api_db)[0]
    iid = str(item["_id"])

    assert client.post(f"/api/v1/users/me/favorites/{iid}", headers=customer_headers).status_code == 200
    favs = client.get("/api/v1/users/me/favorites", headers=customer_headers).json()
    assert iid in favs
    client.delete(f"/api/v1/users/me/favorites/{iid}", headers=customer_headers)
    assert iid not in client.get("/api/v1/users/me/favorites", headers=customer_headers).json()

    # Multiple saved addresses
    a1 = client.post(
        "/api/v1/users/me/addresses",
        json={"label": "Home", "address_text": "Street 12, F-10/2, Islamabad", "area_label": "F-10", "lat": 33.69, "lng": 73.01},
        headers=customer_headers,
    )
    assert a1.status_code == 201
    a2 = client.post(
        "/api/v1/users/me/addresses",
        json={"label": "Office", "address_text": "Blue Area, Islamabad", "area_label": "Blue Area", "lat": 33.71, "lng": 73.06},
        headers=customer_headers,
    )
    assert a2.status_code == 201
    rows = a2.json()
    assert len(rows) == 2
    assert rows[0]["is_default"] is True
    oid2 = rows[1]["id"]
    upd = client.patch(f"/api/v1/users/me/addresses/{oid2}/default", headers=customer_headers).json()
    assert next(x for x in upd if x["id"] == oid2)["is_default"] is True
    rem = client.delete(f"/api/v1/users/me/addresses/{rows[0]['id']}", headers=customer_headers).json()
    assert len(rem) == 1


def test_order_location_heatmap_search_and_notifications(client, api_db, admin_headers, customer_headers):
    burger = menu_repo.get_menu_item_by_slug("crispy-zinger-burger", db=api_db)
    assert burger is not None
    created = client.post(
        "/api/v1/orders",
        headers=customer_headers,
        json={
            "items": [{"menu_item_id": str(burger["_id"]), "quantity": 1}],
            "order_type": "delivery",
            "delivery_location": {
                "area_label": "F-7 Markaz",
                "address_text": "House 5, Street 4, F-7 Markaz, Islamabad",
                "lat": 33.7215,
                "lng": 73.0561,
            },
        },
    )
    assert created.status_code == 201
    ord_data = created.json()
    assert ord_data["estimated_minutes"] >= 20
    assert ord_data["delivery_location"]["area_label"] == "F-7 Markaz"

    # Search orders by item name
    found = client.get("/api/v1/orders/my", params={"search": "zinger"}, headers=customer_headers).json()
    assert any(o["order_number"] == ord_data["order_number"] for o in found)

    # Admin delivery heatmap sees F-7 Markaz + GPS point
    hm = client.get("/api/v1/reports/delivery-heatmap", headers=admin_headers)
    assert hm.status_code == 200
    assert any(z["zone"] == "F-7 Markaz" for z in hm.json()["zones"])
    assert hm.json()["gps_points_count"] >= 1

    # Auto notification created for order placement
    notifs = client.get("/api/v1/notifications/my", headers=customer_headers).json()
    assert any(n["order_number"] == ord_data["order_number"] for n in notifs)

    # Admin marketing broadcast
    bc = client.post(
        "/api/v1/admin/notifications/broadcast",
        headers=admin_headers,
        json={"title": "Weekend Feast!", "body": "Use code FEAST20 for 20% off", "kind": "marketing", "promo_code": "FEAST20"},
    )
    assert bc.status_code == 201
    assert bc.json()["sent_count"] >= 1

    # Mark all read
    assert client.post("/api/v1/notifications/read-all", headers=customer_headers).status_code == 200
    assert client.get("/api/v1/notifications/my/unread-count", headers=customer_headers).json()["unread"] == 0


def test_ai_agent_get_active_deals_tool(api_db, admin_headers, client):
    burger = menu_repo.get_menu_item_by_slug("crispy-zinger-burger", db=api_db)
    assert burger is not None
    deal_res = client.post(
        "/api/v1/admin/deals",
        headers=admin_headers,
        json={
            "title": "Zinger Solo Deal",
            "description": "Quick combo",
            "items": [{"menu_item_id": str(burger["_id"]), "quantity": 1}],
            "deal_price": 450,
            "is_active": True,
        },
    )
    assert deal_res.status_code == 201
    cust = user_repo.get_user_by_email("customer@orderyar.local", db=api_db)
    payload, _, ok = tools.execute_tool_call(
        tool_name="get_active_deals",
        raw_args={},
        current_user=cust,
        session_id="sess-deals-check",
        db=api_db,
    )
    assert ok is True
    assert payload["count"] >= 1
    assert any(d["title"] == "Zinger Solo Deal" for d in payload["deals"])
