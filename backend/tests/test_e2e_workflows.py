"""End-to-end integration test covering all 15 Orderyar workflows + CORS preflight."""

from types import SimpleNamespace

from google.genai import types

from app.agent import orchestrator


class _ScriptedGemini:
    def __init__(self, responses):
        self._responses = list(responses)
        self.models = self

    def generate_content(self, model, contents, config):
        return self._responses.pop(0)


def _fc(name: str, args: dict):
    return SimpleNamespace(
        candidates=[
            SimpleNamespace(
                content=types.Content(
                    role="model",
                    parts=[types.Part(function_call=types.FunctionCall(name=name, args=args))],
                )
            )
        ]
    )


def _txt(text: str):
    return SimpleNamespace(
        candidates=[
            SimpleNamespace(content=types.Content(role="model", parts=[types.Part.from_text(text=text)]))
        ]
    )


def test_cors_preflight_allows_frontend_origin(client) -> None:
    res = client.options(
        "/api/v1/menu",
        headers={
            "Origin": "http://localhost:5173",
            "Access-Control-Request-Method": "GET",
            "Access-Control-Request-Headers": "Authorization,Content-Type",
        },
    )
    assert res.status_code == 200
    assert res.headers.get("access-control-allow-origin") == "http://localhost:5173"


def test_complete_15_workflow_integration(client, api_db, admin_headers) -> None:
    # 1. Customer registration & login
    reg = client.post(
        "/api/v1/auth/register",
        json={
            "name": "Zainab Malik",
            "email": "zainab.e2e@example.com",
            "password": "E2ePassword123!",
            "phone": "+92-301-9998887",
        },
    )
    assert reg.status_code == 201
    login = client.post(
        "/api/v1/auth/login",
        json={"email": "zainab.e2e@example.com", "password": "E2ePassword123!"},
    )
    assert login.status_code == 200
    cust_headers = {"Authorization": f"Bearer {login.json()['access_token']}"}
    cust_doc = api_db["users"].find_one({"email": "zainab.e2e@example.com"})
    assert cust_doc is not None

    # 2. Menu browsing & search
    cats = client.get("/api/v1/categories").json()
    assert len(cats) >= 7
    searched = client.get("/api/v1/menu", params={"search": "zinger"}).json()
    assert len(searched) >= 1
    burger = searched[0]
    burger_stock_start = burger["stock_quantity"]

    # 3. Pre-checkout cart stock check (batch)
    batch_chk = client.post(
        "/api/v1/inventory/check",
        json={"items": [{"menu_item_id": burger["id"], "quantity": 2}]},
    )
    assert batch_chk.status_code == 200
    assert batch_chk.json()[0]["in_stock"] is True

    # 4-8. AI NL ordering -> get_menu -> check_stock -> calculate_bill -> budget check -> alternatives
    fake_ai = _ScriptedGemini(
        [
            _fc("get_menu", {"search": "zinger"}),
            _fc("check_stock", {"item_id": burger["id"], "quantity": 2}),
            _fc(
                "calculate_bill",
                {"items": [{"item_id": burger["id"], "quantity": 2}], "budget": 500},
            ),
            _txt("Exceeds Rs. 500 budget. Please review alternatives or confirm."),
        ]
    )
    turn1 = orchestrator.run_agent_turn(
        message="I want 2 Zinger Burgers under Rs. 500",
        session_id="sess-e2e-full-01",
        current_user=cust_doc,
        db=api_db,
        client_override=fake_ai,
    )
    assert turn1.draft is not None
    assert turn1.draft.within_budget is False
    assert len(turn1.draft.alternatives) > 0
    assert turn1.awaiting_confirmation is True

    # 9-10. Explicit confirmation -> order creation & atomic stock update
    confirm = client.post(
        "/api/v1/agent/confirm-draft",
        headers=cust_headers,
        json={"session_id": "sess-e2e-full-01", "draft_id": turn1.draft.draft_id},
    )
    assert confirm.status_code == 201
    order = confirm.json()["order"]
    assert order["status"] == "Pending"
    assert order["total"] == round(burger["price"] * 2, 2)

    stock_after = client.get(f"/api/v1/inventory/check/{burger['id']}").json()["available_stock"]
    assert stock_after == burger_stock_start - 2

    # 11. Order status tracking (admin advances, customer reads live)
    for st in ["Preparing", "Ready", "Completed"]:
        upd = client.patch(
            f"/api/v1/orders/{order['id']}/status",
            headers=admin_headers,
            json={"status": st},
        )
        assert upd.status_code == 200
        tracked = client.get(f"/api/v1/orders/{order['order_number']}", headers=cust_headers)
        assert tracked.status_code == 200
        assert tracked.json()["status"] == st

    # 12. Admin menu management (create, toggle, update, delete)
    new_item = client.post(
        "/api/v1/menu",
        headers=admin_headers,
        json={
            "name": "E2E Seekh Roll",
            "description": "Fresh paratha wrap with charcoal seekh kebab.",
            "category_id": cats[0]["id"],
            "price": 450.0,
            "image_url": "https://images.unsplash.com/photo-1529006557810-274b9b2fc783?w=600",
            "initial_stock": 10,
            "low_stock_threshold": 3,
            "unit": "roll",
        },
    )
    assert new_item.status_code == 201
    eid = new_item.json()["id"]
    assert client.patch(f"/api/v1/menu/{eid}/availability", headers=admin_headers).json()["is_available"] is False

    # 13. Inventory management
    inv_upd = client.patch(
        f"/api/v1/inventory/{eid}",
        headers=admin_headers,
        json={"stock_quantity": 25},
    )
    assert inv_upd.status_code == 200
    assert inv_upd.json()["stock_quantity"] == 25
    assert client.delete(f"/api/v1/menu/{eid}", headers=admin_headers).status_code == 200

    # 14. Sales reports reflect the newly created order
    tot = client.get("/api/v1/reports/total-orders", headers=admin_headers).json()
    assert tot["total_orders"] >= 4
    daily = client.get("/api/v1/reports/daily-sales", headers=admin_headers).json()
    assert daily["total_revenue"] > 0
    best = client.get("/api/v1/reports/best-selling-items", headers=admin_headers).json()
    assert any(i["name"] == burger["name"] for i in best)

    # 15. Simulated subscription switch
    sub = client.patch(
        "/api/v1/settings/subscription",
        headers=admin_headers,
        json={"plan_tier": "Standard", "status": "active"},
    )
    assert sub.status_code == 200
    assert sub.json()["plan_tier"] == "Standard"
    assert sub.json()["status"] == "active"
    assert sub.json()["is_simulated"] is True
