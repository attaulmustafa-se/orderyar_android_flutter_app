"""Targeted security tests covering headers, JWT claims, injection & forged confirmations."""

import jwt
import pytest

from app.agent.tools import execute_tool_call
from app.core.config import Settings, settings
from app.repositories import agent_session_repo, menu_repo, user_repo


def test_security_headers_present_and_cors_restricted(client) -> None:
    res = client.get("/api/v1/health")
    assert res.status_code == 200
    assert res.headers.get("x-content-type-options") == "nosniff"
    assert res.headers.get("x-frame-options") == "DENY"
    assert res.headers.get("referrer-policy") == "strict-origin-when-cross-origin"


def test_production_rejects_dev_secret_and_wildcard_cors() -> None:
    prod_bad = Settings(
        environment="production",
        jwt_secret_key="dev-only-insecure-secret-key-change-in-env-32bytes",
        cors_origins="*",
    )
    assert prod_bad.cors_origins_list == []
    with pytest.raises(RuntimeError):
        prod_bad.validate_runtime_security()


def test_jwt_missing_required_claims_rejected(client, api_db) -> None:
    customer = user_repo.get_user_by_email("customer@orderyar.local", db=api_db)
    assert customer is not None
    # Token missing `exp` and `iat` must be rejected
    bad_token = jwt.encode(
        {"sub": str(customer["_id"])},
        settings.jwt_secret_key,
        algorithm=settings.jwt_algorithm,
    )
    res = client.get("/api/v1/auth/me", headers={"Authorization": f"Bearer {bad_token}"})
    assert res.status_code == 401


def test_agent_input_sanitization_and_forged_confirmation_blocked(
    client, api_db, customer_headers, second_customer_headers
) -> None:
    # Malformed session_id & draft_id rejected with 422
    assert (
        client.post(
            "/api/v1/agent/chat",
            headers=customer_headers,
            json={"message": "hello", "session_id": "../../admin"},
        ).status_code
        == 422
    )
    assert (
        client.post(
            "/api/v1/agent/confirm-draft",
            headers=customer_headers,
            json={"session_id": "sess-valid-1", "draft_id": "forged-id"},
        ).status_code
        == 422
    )
    # Blank / null-byte message rejected
    assert (
        client.post(
            "/api/v1/agent/chat",
            headers=customer_headers,
            json={"message": "   \x00  "},
        ).status_code
        == 422
    )

    # Save a draft containing an OUT-OF-STOCK item for customer #1
    customer = user_repo.get_user_by_email("customer@orderyar.local", db=api_db)
    mutton = menu_repo.get_menu_item_by_slug("mutton-karahi-half", db=api_db)
    assert customer is not None and mutton is not None

    session_id = "sess-sec-draft-01"
    agent_session_repo.get_or_create_session(session_id, str(customer["_id"]), db=api_db)
    _, draft, ok = execute_tool_call(
        tool_name="calculate_bill",
        raw_args={"items": [{"item_id": str(mutton["_id"]), "quantity": 1}]},
        current_user=customer,
        session_id=session_id,
        db=api_db,
    )
    assert ok is True and draft is not None and draft.can_confirm is False

    # Customer #2 CANNOT confirm customer #1's draft (forged confirmation)
    forged = client.post(
        "/api/v1/agent/confirm-draft",
        headers=second_customer_headers,
        json={"session_id": session_id, "draft_id": draft.draft_id},
    )
    assert forged.status_code == 404

    # Customer #1 cannot confirm an unconfirmable out-of-stock draft (409)
    unconfirmable = client.post(
        "/api/v1/agent/confirm-draft",
        headers=customer_headers,
        json={"session_id": session_id, "draft_id": draft.draft_id},
    )
    assert unconfirmable.status_code == 409


def test_order_quantity_upper_bound_enforced(client, api_db, customer_headers) -> None:
    biryani = menu_repo.get_menu_item_by_slug("special-chicken-biryani", db=api_db)
    assert biryani is not None
    res = client.post(
        "/api/v1/orders",
        headers=customer_headers,
        json={"items": [{"menu_item_id": str(biryani["_id"]), "quantity": 1000}]},
    )
    assert res.status_code == 422


def test_customer_cannot_view_other_customers_order_via_agent(api_db) -> None:
    customer = user_repo.get_user_by_email("customer@orderyar.local", db=api_db)
    second = user_repo.get_user_by_email("second@orderyar.local", db=api_db)
    assert customer is not None and second is not None

    # ORD-2026-1002 belongs to customer #1
    res, _, ok = execute_tool_call(
        tool_name="get_order_status",
        raw_args={"order_id": "ORD-2026-1002"},
        current_user=second,
        session_id="sess-sec-order-01",
        db=api_db,
    )
    assert ok is False and res["error"] == "AuthorizationError"
