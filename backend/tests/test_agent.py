"""Comprehensive tests for the Gemini AI Ordering Agent, tools, RBAC, and safety gates.

Mocks ONLY the external Gemini SDK `generate_content` call while executing ALL real
backend tool declarations, Pydantic validation, MongoDB `agent_sessions`, live menu
pricing, atomic inventory checks, confirmation gating, and duplicate-order locking.
"""

from types import SimpleNamespace

from google.genai import types

from app.agent import orchestrator
from app.agent.tools import execute_tool_call, get_gemini_tools_for_role
from app.repositories import menu_repo, user_repo


class _FakeGeminiClient:
    """Scripted Gemini client returning a sequence of Content responses."""

    def __init__(self, responses):
        self._responses = list(responses)
        self.models = self

    def generate_content(self, model, contents, config):
        if not self._responses:
            return SimpleNamespace(
                candidates=[
                    SimpleNamespace(
                        content=types.Content(
                            role="model",
                            parts=[types.Part.from_text(text="Done.")],
                        )
                    )
                ]
            )
        return self._responses.pop(0)


def _fc_response(name: str, args: dict):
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


def _text_response(text: str):
    return SimpleNamespace(
        candidates=[
            SimpleNamespace(
                content=types.Content(role="model", parts=[types.Part.from_text(text=text)])
            )
        ]
    )


def test_role_scoped_tool_declarations() -> None:
    customer_tools = get_gemini_tools_for_role("customer")[0].function_declarations
    customer_names = {d.name for d in customer_tools}
    assert {
        "get_menu",
        "check_stock",
        "get_available_vouchers",
        "get_active_deals",
        "calculate_bill",
        "create_order",
        "get_order_status",
    } == customer_names
    assert "get_sales_report" not in customer_names
    assert "update_order_status" not in customer_names

    admin_tools = get_gemini_tools_for_role("admin")[0].function_declarations
    admin_names = {d.name for d in admin_tools}
    assert "get_sales_report" in admin_names
    assert "update_order_status" in admin_names


def test_chat_requires_auth_and_handles_missing_api_key(client, customer_headers, monkeypatch) -> None:
    assert client.post("/api/v1/agent/chat", json={"message": "hi"}).status_code == 401

    from app.agent import gemini_client

    monkeypatch.setattr(gemini_client.settings, "gemini_api_key", "")
    res = client.post("/api/v1/agent/chat", headers=customer_headers, json={"message": "hello"})
    assert res.status_code == 503
    assert "AIza" not in res.text
    assert "GEMINI_API_KEY" in res.json()["detail"]


def test_full_tool_loop_over_budget_alternatives_and_confirmation_gate(
    client, api_db, customer_headers
) -> None:
    customer = user_repo.get_user_by_email("customer@orderyar.local", db=api_db)
    burger = menu_repo.get_menu_item_by_slug("crispy-zinger-burger", db=api_db)
    assert customer is not None and burger is not None

    orders_before = api_db["orders"].count_documents({})
    burger_stock_before = api_db["inventory"].find_one({"menu_item_id": burger["_id"]})["stock_quantity"]

    # Script: get_menu -> check_stock -> calculate_bill (budget too low) -> autonomous create_order (MUST BE BLOCKED!) -> final summary
    fake_client = _FakeGeminiClient(
        [
            _fc_response("get_menu", {"search": "zinger"}),
            _fc_response("check_stock", {"item_id": str(burger["_id"]), "quantity": 2}),
            _fc_response(
                "calculate_bill",
                {"items": [{"item_id": str(burger["_id"]), "quantity": 2}], "budget": 600},
            ),
            _fc_response(
                "create_order",
                {"items": [{"item_id": str(burger["_id"]), "quantity": 2}], "customer_id": "spoofed-id"},
            ),
            _text_response("Two Zinger Burgers cost Rs. 1,040, which exceeds Rs. 600. Please confirm or swap."),
        ]
    )

    chat_res = orchestrator.run_agent_turn(
        message="2 Zinger Burgers under Rs. 600",
        session_id="sess-test-gate-01",
        current_user=customer,
        db=api_db,
        client_override=fake_client,
    )

    # Verify tool trace executed in order & autonomous create_order was BLOCKED
    tool_map = {t.tool_name: t.ok for t in chat_res.tools_used}
    assert tool_map["get_menu"] is True
    assert tool_map["check_stock"] is True
    assert tool_map["calculate_bill"] is True
    assert tool_map["create_order"] is False

    # ZERO orders created during chat turn!
    assert api_db["orders"].count_documents({}) == orders_before

    # Draft accurately calculated from MongoDB + flagged over-budget + grounded alternatives
    draft = chat_res.draft
    assert draft is not None
    assert draft.status == "awaiting_confirmation"
    assert draft.total == round(burger["price"] * 2, 2)
    assert draft.within_budget is False
    assert draft.budget_difference < 0
    assert len(draft.alternatives) > 0

    # Explicit confirmation via REST endpoint creates the real order
    confirm_res = client.post(
        "/api/v1/agent/confirm-draft",
        headers=customer_headers,
        json={"session_id": "sess-test-gate-01", "draft_id": draft.draft_id},
    )
    assert confirm_res.status_code == 201
    confirmed = confirm_res.json()
    assert confirmed["order"]["source"] == "ai_agent"
    assert confirmed["order"]["total"] == draft.total
    assert confirmed["order"]["customer_id"] == str(customer["_id"])

    # Stock decremented accurately
    burger_stock_after = api_db["inventory"].find_one({"menu_item_id": burger["_id"]})["stock_quantity"]
    assert burger_stock_after == burger_stock_before - 2

    # Duplicate confirmation MUST be blocked (409 Conflict, still only +1 order!)
    dup_res = client.post(
        "/api/v1/agent/confirm-draft",
        headers=customer_headers,
        json={"session_id": "sess-test-gate-01", "draft_id": draft.draft_id},
    )
    assert dup_res.status_code == 409
    assert api_db["orders"].count_documents({}) == orders_before + 1


def test_rbac_invalid_args_and_admin_tools(api_db) -> None:
    customer = user_repo.get_user_by_email("customer@orderyar.local", db=api_db)
    admin = user_repo.get_user_by_email("admin@orderyar.local", db=api_db)
    assert customer is not None and admin is not None

    # Customer cannot invoke admin-only tools even if dispatched directly
    res_sales, _, ok_sales = execute_tool_call(
        tool_name="get_sales_report",
        raw_args={"period": "total"},
        current_user=customer,
        session_id="sess-rbac",
        db=api_db,
    )
    assert ok_sales is False and res_sales["error"] == "forbidden"

    res_upd, _, ok_upd = execute_tool_call(
        tool_name="update_order_status",
        raw_args={"order_id": "ORD-2026-1003", "status": "Preparing"},
        current_user=customer,
        session_id="sess-rbac",
        db=api_db,
    )
    assert ok_upd is False and res_upd["error"] == "forbidden"

    # Invalid arguments rejected by Pydantic validation
    bad_args, _, ok_bad = execute_tool_call(
        tool_name="check_stock",
        raw_args={"item_id": "abc", "quantity": -5},
        current_user=customer,
        session_id="sess-rbac",
        db=api_db,
    )
    assert ok_bad is False and bad_args["error"] == "invalid_arguments"

    # Unknown tool rejected cleanly
    unk, _, ok_unk = execute_tool_call(
        tool_name="drop_database",
        raw_args={},
        current_user=admin,
        session_id="sess-rbac",
        db=api_db,
    )
    assert ok_unk is False and unk["error"] == "unknown_tool"

    # Admin CAN invoke get_sales_report & update_order_status
    report, _, ok_rep = execute_tool_call(
        tool_name="get_sales_report",
        raw_args={"period": "total"},
        current_user=admin,
        session_id="sess-admin",
        db=api_db,
    )
    assert ok_rep is True and report["total_orders"] >= 3

    upd, _, ok_admin_upd = execute_tool_call(
        tool_name="update_order_status",
        raw_args={"order_id": "ORD-2026-1003", "status": "Preparing"},
        current_user=admin,
        session_id="sess-admin",
        db=api_db,
    )
    assert ok_admin_upd is True and upd["status"] == "Preparing"


def test_session_ownership_enforced(client, api_db, customer_headers, second_customer_headers) -> None:
    customer = user_repo.get_user_by_email("customer@orderyar.local", db=api_db)
    assert customer is not None

    from app.repositories import agent_session_repo

    agent_session_repo.get_or_create_session("sess-private-01", str(customer["_id"]), db=api_db)
    assert (
        client.get("/api/v1/agent/sessions/sess-private-01", headers=customer_headers).status_code
        == 200
    )
    assert (
        client.get("/api/v1/agent/sessions/sess-private-01", headers=second_customer_headers).status_code
        == 403
    )
