"""Bounded single-agent tool-calling orchestrator and confirmation-gate handler."""

from __future__ import annotations

import secrets
from typing import Any

from google.genai import types
from pymongo.database import Database

from app.agent.gemini_client import (
    AgentConfigurationError,
    AgentExternalAPIError,
    get_gemini_client,
)
from app.agent.prompts import build_system_prompt
from app.agent.tools import execute_tool_call, get_gemini_tools_for_role
from app.core.config import settings
from app.core.security import AuthorizationError
from app.models.agent import (
    AgentChatResponse,
    AgentConfirmDraftRequest,
    AgentConfirmDraftResponse,
    AgentMessageEntry,
    AgentSessionResponse,
    OrderDraft,
    SuggestedDealCard,
    SuggestedMenuItemCard,
    ToolExecutionRecord,
)
from app.models.order import OrderCreateRequest, OrderItemRequest
from app.repositories import agent_session_repo
from app.services import order_service
from app.utils.constants import LanguageCode, OrderSource, OrderType
from app.utils.exceptions import ConflictError, NotFoundError
from app.utils.helpers import utc_now

MAX_TOOL_ROUNDS = 6


def _extract_history_contents(messages: list[dict[str, Any]], new_user_text: str) -> list[types.Content]:
    contents: list[types.Content] = []
    for entry in messages[-10:]:
        role = "user" if entry.get("role") == "user" else "model"
        text = str(entry.get("text", "")).strip()
        if text:
            contents.append(types.Content(role=role, parts=[types.Part.from_text(text=text)]))
    contents.append(types.Content(role="user", parts=[types.Part.from_text(text=new_user_text)]))
    return contents


def _parse_draft(raw_draft: dict[str, Any] | None) -> OrderDraft | None:
    if not raw_draft:
        return None
    try:
        return OrderDraft.model_validate(raw_draft)
    except Exception:
        return None


def _ensure_session_ownership(session_doc: dict[str, Any], current_user: dict[str, Any]) -> None:
    if session_doc.get("user_id") != current_user["_id"]:
        raise AuthorizationError("You do not have permission to access this agent session.")


def run_agent_turn(
    *,
    message: str,
    session_id: str | None,
    current_user: dict[str, Any],
    db: Database,
    language: str | None = None,
    order_type: OrderType | None = None,
    table_number: str | None = None,
    client_override: Any | None = None,
) -> AgentChatResponse:
    """Execute one bounded tool-calling turn of the Orderyar AI Ordering Agent.

    Automatic function calling is explicitly disabled so every tool invocation
    passes through Pydantic validation, RBAC checks, and the confirmation gate.
    """
    resolved_session_id = (session_id or f"sess-{secrets.token_hex(6)}").strip()
    session_doc = agent_session_repo.get_or_create_session(
        session_id=resolved_session_id,
        user_id=str(current_user["_id"]),
        db=db,
    )
    _ensure_session_ownership(session_doc, current_user)

    client = client_override if client_override is not None else get_gemini_client()
    user_role = str(current_user.get("role", "customer"))
    effective_lang = language or str(current_user.get("preferred_language", LanguageCode.EN.value))
    tools = get_gemini_tools_for_role(user_role)
    config = types.GenerateContentConfig(
        system_instruction=build_system_prompt(
            current_user["name"],
            user_role,
            preferred_language=effective_lang,
            order_type=order_type.value if order_type else None,
            table_number=table_number,
        ),
        temperature=0.2,
        tools=tools,
        automatic_function_calling=types.AutomaticFunctionCallingConfig(disable=True),
    )

    contents = _extract_history_contents(session_doc.get("messages", []), message.strip())
    tools_used: list[ToolExecutionRecord] = []
    latest_draft: OrderDraft | None = None
    suggested_items: list[SuggestedMenuItemCard] = []
    seen_item_ids: set[str] = set()
    suggested_deals: list[SuggestedDealCard] = []
    seen_deal_ids: set[str] = set()
    final_reply = ""

    for _round in range(MAX_TOOL_ROUNDS):
        try:
            response = client.models.generate_content(
                model=settings.gemini_model,
                contents=contents,
                config=config,
            )
        except (AgentConfigurationError, AgentExternalAPIError):
            raise
        except Exception as exc:
            # Never expose raw provider internals or API keys
            raise AgentExternalAPIError(
                "The AI ordering assistant is temporarily unavailable. Please try again shortly."
            ) from exc

        candidates = getattr(response, "candidates", None) or []
        if not candidates or not getattr(candidates[0], "content", None):
            final_reply = "I could not generate a response right now. Please rephrase your request."
            break

        model_content = candidates[0].content
        parts = getattr(model_content, "parts", None) or []
        function_calls = [p.function_call for p in parts if getattr(p, "function_call", None)]

        if not function_calls:
            text_chunks = [p.text for p in parts if getattr(p, "text", None)]
            final_reply = "\n".join(text_chunks).strip() or (
                getattr(response, "text", None) or "How can I help with your order?"
            )
            break

        # Preserve full model content (including thought signatures if present)
        contents.append(model_content)
        response_parts: list[types.Part] = []

        for fc in function_calls:
            tool_name = str(fc.name)
            raw_args = dict(fc.args) if fc.args else {}
            result_payload, saved_draft, ok = execute_tool_call(
                tool_name=tool_name,
                raw_args=raw_args,
                current_user=current_user,
                session_id=resolved_session_id,
                db=db,
                confirmed=False,  # Autonomous order creation is strictly forbidden in chat
                default_order_type=order_type,
                default_table_number=table_number,
            )
            tools_used.append(
                ToolExecutionRecord(tool_name=tool_name, arguments=raw_args, ok=ok)
            )
            if saved_draft is not None:
                latest_draft = saved_draft

            # Capture structured visual cards for items & deals referenced during chat
            if ok and tool_name == "get_menu":
                for row in (result_payload.get("items") or [])[:8]:
                    iid = str(row.get("item_id") or "")
                    if iid and iid not in seen_item_ids:
                        seen_item_ids.add(iid)
                        groups = row.get("addon_groups") or []
                        addon_summary = ", ".join(str(g.get("name", "")) for g in groups if g.get("name")) or None
                        suggested_items.append(
                            SuggestedMenuItemCard(
                                menu_item_id=iid,
                                name=str(row.get("name", "")),
                                category_name=row.get("category"),
                                price=float(row.get("price", 0)),
                                sale_percent=float(row.get("sale_percent", 0)),
                                effective_price=float(row.get("effective_price", row.get("price", 0))),
                                image_url=row.get("image_url"),
                                is_available=bool(row.get("is_available", True)),
                                stock_quantity=int(row.get("stock_quantity", 0)),
                                has_spice_level=bool(row.get("has_spice_level", False)),
                                addon_summary=addon_summary,
                            )
                        )
            elif ok and tool_name == "get_active_deals":
                for d in (result_payload.get("deals") or [])[:6]:
                    did = str(d.get("deal_id") or "")
                    if did and did not in seen_deal_ids:
                        seen_deal_ids.add(did)
                        suggested_deals.append(
                            SuggestedDealCard(
                                deal_id=did,
                                title=str(d.get("title", "")),
                                description=d.get("description"),
                                image_url=d.get("image_url"),
                                original_price=float(d.get("original_price", 0)),
                                deal_price=float(d.get("deal_price", 0)),
                                savings_percent=float(d.get("savings_percent", 0)),
                                items=list(d.get("items") or []),
                            )
                        )

            response_parts.append(
                types.Part.from_function_response(name=tool_name, response=result_payload)
            )

        contents.append(types.Content(role="user", parts=response_parts))
    else:
        final_reply = (
            "I reached the maximum number of lookup steps for this message. "
            "Please simplify your request or review the menu directly."
        )

    now = utc_now()
    agent_session_repo.append_messages(
        resolved_session_id,
        [
            {"role": "user", "text": message.strip(), "created_at": now, "tools_used": []},
            {
                "role": "assistant",
                "text": final_reply,
                "created_at": now,
                "tools_used": [t.model_dump() for t in tools_used],
            },
        ],
        db=db,
    )

    # Return newly generated draft or existing awaiting_confirmation draft
    active_draft = latest_draft
    if active_draft is None:
        refreshed = agent_session_repo.get_session(resolved_session_id, db=db)
        parsed = _parse_draft(refreshed.get("active_draft") if refreshed else None)
        if parsed and parsed.status == "awaiting_confirmation":
            active_draft = parsed

    return AgentChatResponse(
        session_id=resolved_session_id,
        reply=final_reply,
        draft=active_draft,
        tools_used=tools_used,
        suggested_items=suggested_items[:6],
        suggested_deals=suggested_deals[:4],
        awaiting_confirmation=bool(
            active_draft
            and active_draft.status == "awaiting_confirmation"
            and active_draft.can_confirm
        ),
    )


def get_session_state(
    session_id: str,
    current_user: dict[str, Any],
    db: Database,
) -> AgentSessionResponse:
    session_doc = agent_session_repo.get_session(session_id, db=db)
    if session_doc is None:
        raise NotFoundError(f"Agent session '{session_id}' not found.")
    _ensure_session_ownership(session_doc, current_user)

    messages = [
        AgentMessageEntry(
            role=m["role"],
            text=m["text"],
            created_at=m["created_at"],
            tools_used=[ToolExecutionRecord(**t) for t in m.get("tools_used", [])],
        )
        for m in session_doc.get("messages", [])
    ]
    return AgentSessionResponse(
        session_id=session_doc["session_id"],
        messages=messages,
        active_draft=_parse_draft(session_doc.get("active_draft")),
        updated_at=session_doc["updated_at"],
    )


def confirm_order_draft(
    payload: AgentConfirmDraftRequest,
    current_user: dict[str, Any],
    db: Database,
) -> AgentConfirmDraftResponse:
    """Explicit confirmation gate: atomically locks draft, verifies stock/prices, creates order."""
    locked_session = agent_session_repo.acquire_draft_confirmation_lock(
        session_id=payload.session_id,
        user_id=str(current_user["_id"]),
        draft_id=payload.draft_id,
        db=db,
    )
    active_draft = locked_session.get("active_draft") or {}
    draft_items = active_draft.get("items") or []
    if not draft_items:
        agent_session_repo.release_draft_confirmation_lock(payload.session_id, payload.draft_id, db=db)
        raise ConflictError("The pending order draft contains no items.")
    if not active_draft.get("can_confirm", True):
        agent_session_repo.release_draft_confirmation_lock(payload.session_id, payload.draft_id, db=db)
        raise ConflictError(
            "This draft contains unavailable or out-of-stock items and cannot be confirmed."
        )

    try:
        resolved_order_type = payload.order_type or OrderType(
            active_draft.get("order_type", OrderType.TAKEAWAY.value)
        )
        resolved_table = payload.table_number or active_draft.get("table_number")
        resolved_voucher = (
            payload.voucher_code
            if payload.voucher_code is not None
            else active_draft.get("voucher_code")
        )
        resolved_notes = (
            payload.notes
            if payload.notes is not None
            else active_draft.get("order_notes")
        )
        order_req = OrderCreateRequest(
            items=[
                OrderItemRequest(
                    menu_item_id=i["menu_item_id"],
                    quantity=int(i["quantity"]),
                    notes=i.get("notes"),
                )
                for i in draft_items
            ],
            payment_status=payload.payment_status,
            source=OrderSource.AI_AGENT,
            order_type=resolved_order_type,
            table_number=resolved_table,
            qr_token=payload.qr_token,
            voucher_code=resolved_voucher,
            notes=resolved_notes,
        )
        created_order = order_service.create_order(order_req, current_user=current_user, db=db)
    except Exception:
        agent_session_repo.release_draft_confirmation_lock(payload.session_id, payload.draft_id, db=db)
        raise

    agent_session_repo.mark_draft_confirmed(
        payload.session_id,
        payload.draft_id,
        created_order.order_number,
        db=db,
    )
    return AgentConfirmDraftResponse(
        session_id=payload.session_id,
        draft_id=payload.draft_id,
        order=created_order,
        message=f"Order {created_order.order_number} confirmed and sent to the kitchen.",
    )


def discard_draft(
    session_id: str,
    current_user: dict[str, Any],
    db: Database,
) -> dict[str, str]:
    agent_session_repo.discard_active_draft(session_id, str(current_user["_id"]), db=db)
    return {"message": "Pending order draft discarded.", "session_id": session_id}
