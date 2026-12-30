"""Automated tests for admin-managed home screen Hero Banners / Promotional Posters."""


def test_hero_banner_crud_and_public_filtering(client, admin_headers, customer_headers):
    # Customer cannot create banners
    forbidden = client.post(
        "/api/v1/admin/banners",
        json={"title": "Hack", "image_url": "https://example.com/x.jpg"},
        headers=customer_headers,
    )
    assert forbidden.status_code == 403

    # Admin creates an active banner (order 1) and a hidden banner (order 0)
    b1 = client.post(
        "/api/v1/admin/banners",
        json={
            "title": "Weekend Feast",
            "subtitle": "20% off pizzas & desi platters",
            "badge_text": "LIMITED OFFER",
            "cta_label": "Order Now",
            "image_url": "https://res.cloudinary.com/demo/image/upload/weekend.jpg",
            "target_route": "/menu",
            "display_order": 1,
            "hide_text_overlay": True,
            "is_active": True,
        },
        headers=admin_headers,
    )
    assert b1.status_code == 201
    b1_id = b1.json()["id"]
    assert b1.json()["hide_text_overlay"] is True

    b2 = client.post(
        "/api/v1/admin/banners",
        json={
            "title": "Draft Poster",
            "image_url": "https://res.cloudinary.com/demo/image/upload/draft.jpg",
            "display_order": 0,
            "is_active": False,
        },
        headers=admin_headers,
    )
    assert b2.status_code == 201
    b2_id = b2.json()["id"]

    # Public endpoint returns ONLY active banners
    pub = client.get("/api/v1/banners")
    assert pub.status_code == 200
    assert [x["id"] for x in pub.json()] == [b1_id]

    # Admin endpoint returns both
    all_res = client.get("/api/v1/admin/banners", headers=admin_headers)
    assert all_res.status_code == 200
    assert len(all_res.json()) == 2

    # Admin activates draft & verifies ordering (display_order 0 comes before 1)
    upd = client.patch(
        f"/api/v1/admin/banners/{b2_id}",
        json={"is_active": True, "hide_text_overlay": True},
        headers=admin_headers,
    )
    assert upd.status_code == 200
    pub2 = client.get("/api/v1/banners").json()
    assert [x["id"] for x in pub2] == [b2_id, b1_id]

    # Admin deletes banner
    deleted = client.delete(f"/api/v1/admin/banners/{b1_id}", headers=admin_headers)
    assert deleted.status_code == 200
    assert [x["id"] for x in client.get("/api/v1/banners").json()] == [b2_id]
