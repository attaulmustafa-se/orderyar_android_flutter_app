"""Automated tests for multilingual preferences, notes, vouchers, and AI agent tools."""

from app.agent.prompts import build_system_prompt
from app.agent.tools import execute_tool_call
from app.repositories import menu_repo


def test_user_language_preference_persistence(client, customer_headers):
    for lang in ("ur", "roman_ur", "en"):
        resp = client.patch(
            "/api/v1/users/me/language",
            json={"preferred_language": lang},
            headers=customer_headers,
        )
        assert resp.status_code == 200, resp.text
        assert resp.json()["preferred_language"] == lang


def test_multilingual_prompt_covers_urdu_roman_urdu_and_safety():
    p_roman = build_system_prompt("Ayesha", "customer", preferred_language="roman_ur", table_number="4")
    assert "Roman Urdu" in p_roman
    assert "Mujhe do zinger burger chahiye" in p_roman
    assert "Table" in p_roman or "table number: 4" in p_roman
    assert "NEVER approve cancellations" in p_roman

    p_urdu = build_system_prompt("Ayesha", "customer", preferred_language="ur")
    assert "اردو" in p_urdu


def test_agent_voucher_tool_notes_and_confirmation_gate(api_db, client, customer_headers):
    burger = next(
        i for i in menu_repo.get_menu_with_inventory(search="Crispy Zinger Burger", db=api_db)
        if i["name"] == "Crispy Zinger Burger"
    )
    customer = api_db["users"].find_one({"email": "customer@orderyar.local"})
    session_id = "sess-notes-voucher-test"

    # Available vouchers tool returns real MongoDB vouchers
    v_res, _, ok = execute_tool_call(
        tool_name="get_available_vouchers",
        raw_args={},
        current_user=customer,
        session_id=session_id,
        db=api_db,
    )
    assert ok is True
    assert any(v["code"] == "WELCOME10" for v in v_res["vouchers"])

    # calculate_bill preserves item notes, order notes, voucher discount, and table number
    bill_res, draft, ok = execute_tool_call(
        tool_name="calculate_bill",
        raw_args={
            "items": [
                {"item_id": str(burger["_id"]), "quantity": 2, "notes": "Ek mein mayonnaise mat dalna"}
            ],
            "budget": 2000,
            "voucher_code": "WELCOME10",
            "order_type": "dine_in",
            "table_number": "4",
            "order_notes": "Pack extra tissues",
        },
        current_user=customer,
        session_id=session_id,
        db=api_db,
    )
    assert ok is True
    assert draft is not None
    assert bill_res["within_budget"] is True
    assert bill_res["voucher_code"] == "WELCOME10"
    assert bill_res["discount_amount"] > 0
    assert bill_res["items"][0]["notes"] == "Ek mein mayonnaise mat dalna"
    assert bill_res["order_notes"] == "Pack extra tissues"
    assert bill_res["table_number"] == "4"

    # Autonomous create_order remains BLOCKED without explicit confirmation
    blocked, _, ok = execute_tool_call(
        tool_name="create_order",
        raw_args={"items": [{"item_id": str(burger["_id"]), "quantity": 2}]},
        current_user=customer,
        session_id=session_id,
        db=api_db,
        confirmed=False,
    )
    assert ok is False
    assert blocked["error"] == "confirmation_required"
