"""Automated tests for admin-configurable spice level and paid addon groups/checklists."""


def test_admin_configurable_spice_and_addons_pricing(client, admin_headers, customer_headers):
    cats = client.get("/api/v1/categories").json()
    cat_id = cats[0]["id"]

    # Admin creates a Pizza with spice level + Extra Toppings checklist + Fries + Beverage
    pizza_res = client.post(
        "/api/v1/menu",
        json={
            "name": "Crown Crust Test Pizza",
            "description": "Loaded test pizza.",
            "category_id": cat_id,
            "price": 1200,
            "image_url": "https://images.unsplash.com/photo-1513104890138-7c749659a591?w=600",
            "initial_stock": 10,
            "has_spice_level": True,
            "addon_groups": [
                {
                    "name": "Extra Toppings",
                    "selection_type": "multi",
                    "options": [
                        {"name": "Extra Cheese", "extra_price": 150},
                        {"name": "Black Olives", "extra_price": 80},
                    ],
                },
                {
                    "name": "Fries & Sides",
                    "selection_type": "multi",
                    "options": [{"name": "Masala Fries", "extra_price": 200}],
                },
                {
                    "name": "Beverage",
                    "selection_type": "single",
                    "options": [{"name": "Chilled Soft Drink", "extra_price": 130}],
                },
            ],
        },
        headers=admin_headers,
    )
    assert pizza_res.status_code == 201
    pizza = pizza_res.json()
    assert pizza["has_spice_level"] is True
    assert len(pizza["addon_groups"]) == 3

    # Customer orders 2 pizzas with Extra Cheese (+150) + Masala Fries (+200)
    # Client attempts to spoof extra_price=0 and total=1 — backend MUST ignore both!
    ord_res = client.post(
        "/api/v1/orders",
        json={
            "order_type": "takeaway",
            "total": 1,
            "items": [
                {
                    "menu_item_id": pizza["id"],
                    "quantity": 2,
                    "notes": "Well done",
                    "selected_addons": [
                        {"group_name": "Extra Toppings", "option_name": "Extra Cheese", "extra_price": 0},
                        {"group_name": "Fries & Sides", "option_name": "Masala Fries", "extra_price": 0},
                    ],
                }
            ],
        },
        headers=customer_headers,
    )
    assert ord_res.status_code == 201
    order = ord_res.json()
    # Expected unit price: 1200 + 150 + 200 = 1550; line total for qty 2 = 3100
    assert order["items"][0]["unit_price"] == 1550.0
    assert order["items"][0]["line_total"] == 3100.0
    assert order["total"] == 3100.0
    assert "Extra Cheese" in (order["items"][0]["notes"] or "")

    # Admin disables spice level and edits addons to remove Fries
    upd = client.patch(
        f"/api/v1/menu/{pizza['id']}",
        json={
            "has_spice_level": False,
            "addon_groups": [
                {
                    "name": "Chutney & Raita",
                    "selection_type": "multi",
                    "options": [{"name": "Mint Chutney", "extra_price": 60}],
                }
            ],
        },
        headers=admin_headers,
    )
    assert upd.status_code == 200
    assert upd.json()["has_spice_level"] is False
    assert upd.json()["addon_groups"][0]["name"] == "Chutney & Raita"
