"""Tests for Category image_url, Profile edit (PATCH /users/me), and Safepay/Card payment checkout."""


def test_category_image_profile_edit_and_payment_checkout(client, admin_headers, customer_headers):
    # Admin creates a category with image_url
    cat = client.post(
        "/api/v1/categories",
        json={
            "name": "Artisan Pizzas",
            "description": "Stone-baked pizzas",
            "image_url": "https://res.cloudinary.com/demo/image/upload/pizza.jpg",
            "display_order": 9,
        },
        headers=admin_headers,
    )
    assert cat.status_code == 201
    assert cat.json()["image_url"] == "https://res.cloudinary.com/demo/image/upload/pizza.jpg"

    # Customer updates own profile name & phone
    upd = client.patch(
        "/api/v1/users/me",
        json={"name": "Ali Hassan", "phone": "+92 300 5550199"},
        headers=customer_headers,
    )
    assert upd.status_code == 200
    assert upd.json()["name"] == "Ali Hassan"
    assert upd.json()["phone"] == "+92 300 5550199"
    assert upd.json()["role"] == "customer"

    # Payment config returns supported methods without leaking secrets
    cfg = client.get("/api/v1/payments/config")
    assert cfg.status_code == 200
    assert "safepay" in cfg.json()["supported_methods"]
    assert "card" in cfg.json()["supported_methods"]

    # Safepay sandbox/demo checkout succeeds
    sp = client.post(
        "/api/v1/payments/checkout",
        json={"method": "safepay", "amount": 1500, "currency": "PKR"},
        headers=customer_headers,
    )
    assert sp.status_code == 200
    assert sp.json()["approved"] is True
    assert sp.json()["reference"].startswith("SFY-")

    # Card checkout requires valid last4 only (PCI-safe)
    card = client.post(
        "/api/v1/payments/checkout",
        json={"method": "card", "amount": 1500, "card_last4": "4242", "card_holder": "Ali Hassan"},
        headers=customer_headers,
    )
    assert card.status_code == 200
    assert card.json()["approved"] is True
    assert "4242" in card.json()["message"]
