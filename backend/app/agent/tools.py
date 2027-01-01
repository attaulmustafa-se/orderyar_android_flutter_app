"""Structured Gemini function declarations and real backend tool dispatchers.

Supported tools:
  1. get_menu()
  2. check_stock(item_id, quantity)
  3. get_available_vouchers()
  4. calculate_bill(items, budget, voucher_code, order_type, table_number, order_notes)
  5. create_order(items, customer_id)       [Confirmation-gated — NEVER autonomous in chat]
  6. get_order_status(order_id)             [Ownership-checked]
  7. get_sales_report(period)               [Admin-only]
  8. update_order_status(order_id, status)  [Admin-only]

Every price, discount, stock count, bill total, order, and report comes strictly
from MongoDB via the deterministic backend services.
"""

from __future__ import annotations

import secrets
from typing import Any

from google.genai import types
from pydantic import ValidationError as PydanticValidationError
from pymongo.database import Database

from app.core.config import settings
from app.core.security import AuthorizationError
from app.models.agent import (
    CalculateBillArgs,
    CheckStockArgs,
    CreateOrderArgs,
    DraftAlternative,
    DraftOrderItem,
    GetActiveDealsArgs,
    GetAvailableVouchersArgs,
    GetMenuArgs,
    GetOrderStatusArgs,
    GetSalesReportArgs,
    OrderDraft,
    UpdateOrderStatusArgs,
)
from app.models.order import OrderCreateRequest, OrderItemRequest, OrderStatusUpdateRequest
from app.repositories import agent_session_repo, menu_repo, order_repo
from app.services import (
    billing_service,
    deal_service,
    inventory_service,
    menu_service,
    order_service,
    report_service,
    voucher_service,
)
from app.utils.constants import OrderSource, OrderType, PaymentStatus, UserRole
from app.utils.exceptions import (
    ConflictError,
    InsufficientStockError,
    NotFoundError,
    ValidationError,
)
from app.utils.helpers import utc_now

ADMIN_ONLY_TOOLS = {"get_sales_report", "update_order_status"}


def _build_declarations(include_admin: bool = False) -> list[types.FunctionDeclaration]:
    decls: list[types.FunctionDeclaration] = [
        types.FunctionDeclaration(
            name="get_menu",
            description=(
                "Retrieve current restaurant menu items, live PKR prices, categories, "
                "availability, and stock counts directly from MongoDB."
            ),
            parameters=types.Schema(
                type=types.Type.OBJECT,
                properties={
                    "search": types.Schema(
                        type=types.Type.STRING,
                        description="Optional keyword search across dish names, descriptions, and tags.",
                    ),
                    "category": types.Schema(
                        type=types.Type.STRING,
                        description="Optional category name filter.",
                    ),
                    "available_only": types.Schema(
                        type=types.Type.BOOLEAN,
                        description="If true, return only currently available items.",
                    ),
                    "max_price": types.Schema(
                        type=types.Type.NUMBER,
                        description="Optional maximum unit price in PKR.",
                    ),
                },
            ),
        ),
        types.FunctionDeclaration(
            name="check_stock",
            description=(
                "Check live inventory quantity and availability for a specific menu item "
                "in MongoDB before recommending or adding it to an order."
            ),
            parameters=types.Schema(
                type=types.Type.OBJECT,
                properties={
                    "item_id": types.Schema(
                        type=types.Type.STRING,
                        description="The MongoDB menu item ID returned by get_menu().",
                    ),
                    "quantity": types.Schema(
                        type=types.Type.INTEGER,
                        description="Desired quantity to verify (minimum 1).",
                    ),
                },
                required=["item_id", "quantity"],
            ),
        ),
        types.FunctionDeclaration(
            name="get_available_vouchers",
            description=(
                "Retrieve currently active, non-expired discount vouchers from MongoDB "
                "so you can explain eligible deals accurately."
            ),
            parameters=types.Schema(type=types.Type.OBJECT, properties={}),
        ),
        types.FunctionDeclaration(
            name="get_active_deals",
            description=(
                "Retrieve all active exclusive combo/bundle deals created by the restaurant "
                "admin (items paired together, quantities, original PKR price, deal price, savings %)."
            ),
            parameters=types.Schema(type=types.Type.OBJECT, properties={}),
        ),
        types.FunctionDeclaration(
            name="calculate_bill",
            description=(
                "Deterministically calculate subtotal, delivery fee, tax, verified voucher "
                "discount, and total strictly from live MongoDB prices. Also saves an order "
                "draft (with optional custom item/order notes, order type, and table number) "
                "awaiting explicit customer confirmation."
            ),
            parameters=types.Schema(
                type=types.Type.OBJECT,
                properties={
                    "items": types.Schema(
                        type=types.Type.ARRAY,
                        description="List of items, quantities, and optional per-item notes.",
                        items=types.Schema(
                            type=types.Type.OBJECT,
                            properties={
                                "item_id": types.Schema(type=types.Type.STRING),
                                "quantity": types.Schema(type=types.Type.INTEGER),
                                "notes": types.Schema(
                                    type=types.Type.STRING,
                                    description="Optional special instruction (e.g. 'no mayo in one').",
                                ),
                            },
                            required=["item_id", "quantity"],
                        ),
                    ),
                    "budget": types.Schema(
                        type=types.Type.NUMBER,
                        description="Optional maximum customer budget in PKR.",
                    ),
                    "voucher_code": types.Schema(
                        type=types.Type.STRING,
                        description="Optional voucher code requested by the customer.",
                    ),
                    "order_type": types.Schema(
                        type=types.Type.STRING,
                        description="Optional order type: 'dine_in', 'takeaway', or 'delivery'.",
                    ),
                    "table_number": types.Schema(
                        type=types.Type.STRING,
                        description="Optional table number for dine-in QR orders.",
                    ),
                    "order_notes": types.Schema(
                        type=types.Type.STRING,
                        description="Optional order-level note (e.g. 'pack separately', 'call before delivery').",
                    ),
                },
                required=["items"],
            ),
        ),
        types.FunctionDeclaration(
            name="create_order",
            description=(
                "Create a confirmed restaurant order. BLOCKED unless the customer has "
                "explicitly confirmed the draft via the backend confirmation gate."
            ),
            parameters=types.Schema(
                type=types.Type.OBJECT,
                properties={
                    "items": types.Schema(
                        type=types.Type.ARRAY,
                        items=types.Schema(
                            type=types.Type.OBJECT,
                            properties={
                                "item_id": types.Schema(type=types.Type.STRING),
                                "quantity": types.Schema(type=types.Type.INTEGER),
                                "notes": types.Schema(type=types.Type.STRING),
                            },
                            required=["item_id", "quantity"],
                        ),
                    ),
                    "customer_id": types.Schema(
                        type=types.Type.STRING,
                        description="Ignored server-side; JWT identity is always enforced.",
                    ),
                },
                required=["items"],
            ),
        ),
        types.FunctionDeclaration(
            name="get_order_status",
            description="Retrieve the current status and summary of an existing order by ID or order number.",
            parameters=types.Schema(
                type=types.Type.OBJECT,
                properties={
                    "order_id": types.Schema(
                        type=types.Type.STRING,
                        description="Order number (e.g. ORD-2026-1002) or MongoDB order ID.",
                    ),
                },
                required=["order_id"],
            ),
        ),
    ]

    if include_admin:
        decls.extend(
            [
                types.FunctionDeclaration(
                    name="get_sales_report",
                    description="Retrieve live restaurant sales reports from MongoDB (admin only).",
                    parameters=types.Schema(
                        type=types.Type.OBJECT,
                        properties={
                            "period": types.Schema(
                                type=types.Type.STRING,
                                description="Report type: 'daily', 'monthly', 'total', or 'best_selling'.",
                            ),
                            "limit_or_window": types.Schema(
                                type=types.Type.INTEGER,
                                description="Number of days, months, or top items to return (1-30).",
                            ),
                        },
                        required=["period"],
                    ),
                ),
                types.FunctionDeclaration(
                    name="update_order_status",
                    description=(
                        "Update a restaurant order's status along Pending -> Preparing -> "
                        "Ready -> Completed (admin only). Cancellations require the approval workflow."
                    ),
                    parameters=types.Schema(
                        type=types.Type.OBJECT,
                        properties={
                            "order_id": types.Schema(type=types.Type.STRING),
                            "status": types.Schema(
                                type=types.Type.STRING,
                                description="Target status: Pending, Preparing, Ready, or Completed.",
                            ),
                        },
                        required=["order_id", "status"],
                    ),
                ),
            ]
        )
    return decls


def get_gemini_tools_for_role(role: str) -> list[types.Tool]:
    """Return role-scoped Gemini Tool declarations."""
    is_admin = role == UserRole.ADMIN.value
    return [types.Tool(function_declarations=_build_declarations(include_admin=is_admin))]


def _find_grounded_alternatives(
    *,
    requested_items: list[DraftOrderItem],
    budget: float | None,
    total: float,
    db: Database,
) -> list[DraftAlternative]:
    all_items = menu_repo.get_menu_with_inventory(available_only=True, db=db)
    in_stock_pool = [i for i in all_items if int(i.get("stock_quantity", 0)) > 0]
    selected_ids = {i.menu_item_id for i in requested_items}
    alternatives: list[DraftAlternative] = []
    seen_ids: set[str] = set()

    for line in requested_items:
        if line.in_stock:
            continue
        live_requested = menu_repo.get_menu_item_with_inventory_by_id(line.menu_item_id, db=db)
        target_cat = str(live_requested["category_id"]) if live_requested else None
        candidates = [
            c
            for c in in_stock_pool
            if str(c["_id"]) not in selected_ids
            and str(c["_id"]) not in seen_ids
            and (target_cat is None or str(c["category_id"]) == target_cat)
        ]
        candidates.sort(key=lambda c: abs(float(c["price"]) - line.unit_price))
        for cand in candidates[:2]:
            cid = str(cand["_id"])
            seen_ids.add(cid)
            alternatives.append(
                DraftAlternative(
                    menu_item_id=cid,
                    name=cand["name"],
                    category_name=cand.get("category_name"),
                    price=round(float(cand["price"]), 2),
                    stock_quantity=int(cand.get("stock_quantity", 0)),
                    reason=f"In-stock alternative for '{line.name}'",
                )
            )

    if budget is not None and total > budget:
        max_affordable = max(float(budget) / max(len(requested_items), 1), 150.0)
        cheaper = [
            c
            for c in in_stock_pool
            if str(c["_id"]) not in selected_ids
            and str(c["_id"]) not in seen_ids
            and float(c["price"]) <= max(float(budget), max_affordable)
        ]
        cheaper.sort(key=lambda c: float(c["price"]))
        for cand in cheaper[:3]:
            cid = str(cand["_id"])
            seen_ids.add(cid)
            alternatives.append(
                DraftAlternative(
                    menu_item_id=cid,
                    name=cand["name"],
                    category_name=cand.get("category_name"),
                    price=round(float(cand["price"]), 2),
                    stock_quantity=int(cand.get("stock_quantity", 0)),
                    reason=f"Budget-friendly option (under Rs. {budget:,.0f})",
                )
            )

    return alternatives[:5]


def _tool_get_menu(args: GetMenuArgs, db: Database) -> dict[str, Any]:
    items = menu_service.list_menu_items(
        search=args.search,
        available_only=args.available_only,
        max_price=args.max_price,
        db=db,
    )
    if args.category:
        needle = args.category.strip().lower()
        items = [
            item
            for item in items
            if item.category_name and needle in item.category_name.lower()
        ]
    return {
        "currency": settings.default_currency,
        "count": len(items),
        "items": [
            {
                "item_id": item.id,
                "name": item.name,
                "category": item.category_name,
                "description": item.description,
                "price": item.price,
                "sale_percent": getattr(item, "sale_percent", 0),
                "effective_price": getattr(item, "effective_price", item.price),
                "image_url": item.image_url,
                "is_available": item.is_available,
                "stock_quantity": item.stock_quantity,
                "has_spice_level": bool(getattr(item, "has_spice_level", False)),
                "addon_groups": [
                    {
                        "name": g.name,
                        "options": [{"name": o.name, "extra_price": o.extra_price} for o in g.options],
                    }
                    for g in (getattr(item, "addon_groups", None) or [])
                ],
                "tags": item.tags,
            }
            for item in items
        ],
    }


def _tool_check_stock(args: CheckStockArgs, db: Database) -> dict[str, Any]:
    result = inventory_service.check_item_stock(args.item_id, quantity=args.quantity, db=db)
    return result.model_dump()


def _tool_get_available_vouchers(db: Database) -> dict[str, Any]:
    vouchers = voucher_service.list_available_vouchers(db=db)
    return {
        "currency": settings.default_currency,
        "count": len(vouchers),
        "vouchers": [
            {
                "code": v.code,
                "description": v.description,
                "discount_type": v.discount_type.value,
                "discount_value": v.discount_value,
                "min_order_amount": v.min_order_amount,
                "max_discount": v.max_discount,
                "expiry_date": v.expiry_date.isoformat() if v.expiry_date else None,
            }
            for v in vouchers
        ],
    }


def _tool_get_active_deals(db: Database) -> dict[str, Any]:
    deals = deal_service.list_deals(active_only=True, db=db)
    return {
        "currency": settings.default_currency,
        "count": len(deals),
        "deals": [
            {
                "deal_id": d.id,
                "title": d.title,
                "description": d.description,
                "image_url": d.image_url,
                "original_price": d.original_price,
                "deal_price": d.deal_price,
                "savings_percent": d.savings_percent,
                "items": [i.model_dump() for i in d.items],
            }
            for d in deals
        ],
    }


def _tool_calculate_bill(
    args: CalculateBillArgs,
    *,
    session_id: str,
    current_user: dict[str, Any],
    default_order_type: OrderType | None,
    default_table_number: str | None,
    db: Database,
) -> tuple[dict[str, Any], OrderDraft]:
    # Consolidate duplicate lines while merging item-level notes
    qty_by_id: dict[str, int] = {}
    notes_by_id: dict[str, list[str]] = {}
    for entry in args.items:
        qty_by_id[entry.item_id] = qty_by_id.get(entry.item_id, 0) + int(entry.quantity)
        if entry.notes and entry.notes.strip():
            notes_by_id.setdefault(entry.item_id, []).append(entry.notes.strip()[:200])

    requested_for_pricing = [
        {
            "menu_item_id": item_id,
            "quantity": qty,
            "notes": "; ".join(notes_by_id[item_id])[:200] if notes_by_id.get(item_id) else None,
        }
        for item_id, qty in qty_by_id.items()
    ]

    effective_order_type = args.order_type or default_order_type or OrderType.TAKEAWAY
    effective_table = args.table_number or default_table_number
    if effective_table and effective_order_type == OrderType.TAKEAWAY and not args.order_type:
        effective_order_type = OrderType.DINE_IN

    base_bill = billing_service.calculate_order_bill(
        requested_items=requested_for_pricing,
        order_type=effective_order_type,
        voucher=None,
        db=db,
    )

    voucher_doc = None
    voucher_error: str | None = None
    if args.voucher_code and args.voucher_code.strip():
        try:
            voucher_doc = voucher_service.check_voucher_eligibility(
                code=args.voucher_code,
                subtotal=base_bill["subtotal"],
                order_type=effective_order_type,
                customer_id=current_user["_id"],
                db=db,
            )
        except (NotFoundError, ValidationError, ConflictError) as exc:
            voucher_error = str(exc)

    priced = billing_service.calculate_order_bill(
        requested_items=requested_for_pricing,
        order_type=effective_order_type,
        voucher=voucher_doc,
        db=db,
    )

    draft_items: list[DraftOrderItem] = []
    has_stock_issues = False
    for line in priced["items"]:
        stock_check = inventory_service.check_item_stock(
            str(line["menu_item_id"]),
            quantity=int(line["quantity"]),
            db=db,
        )
        if not stock_check.in_stock:
            has_stock_issues = True
        draft_items.append(
            DraftOrderItem(
                menu_item_id=str(line["menu_item_id"]),
                name=line["name"],
                unit_price=float(line["unit_price"]),
                quantity=int(line["quantity"]),
                line_total=float(line["line_total"]),
                notes=line.get("notes"),
                in_stock=stock_check.in_stock,
                available_stock=stock_check.available_stock,
                is_available=stock_check.is_menu_available,
            )
        )

    total = float(priced["total"])
    within_budget: bool | None = None
    budget_diff: float | None = None
    if args.budget is not None:
        within_budget = total <= float(args.budget)
        budget_diff = round(float(args.budget) - total, 2)

    alternatives = (
        _find_grounded_alternatives(
            requested_items=draft_items,
            budget=args.budget,
            total=total,
            db=db,
        )
        if (has_stock_issues or within_budget is False)
        else []
    )

    draft = OrderDraft(
        draft_id=f"drf-{secrets.token_hex(6)}",
        status="awaiting_confirmation",
        items=draft_items,
        subtotal=float(priced["subtotal"]),
        delivery_fee=float(priced["delivery_fee"]),
        tax_rate=float(priced["tax_rate"]),
        tax_amount=float(priced["tax_amount"]),
        discount_amount=float(priced["discount_amount"]),
        voucher_code=priced["voucher_code"],
        voucher_error=voucher_error,
        total=total,
        currency=settings.default_currency,
        order_type=effective_order_type,
        table_number=effective_table,
        order_notes=args.order_notes.strip()[:400] if args.order_notes and args.order_notes.strip() else None,
        budget=float(args.budget) if args.budget is not None else None,
        within_budget=within_budget,
        budget_difference=budget_diff,
        has_stock_issues=has_stock_issues,
        can_confirm=not has_stock_issues,
        alternatives=alternatives,
        created_at=utc_now(),
    )
    agent_session_repo.save_active_draft(session_id, draft.model_dump(mode="python"), db=db)

    return (
        {
            "draft_id": draft.draft_id,
            "currency": draft.currency,
            "order_type": draft.order_type.value,
            "table_number": draft.table_number,
            "order_notes": draft.order_notes,
            "items": [i.model_dump() for i in draft.items],
            "subtotal": draft.subtotal,
            "delivery_fee": draft.delivery_fee,
            "tax_amount": draft.tax_amount,
            "discount_amount": draft.discount_amount,
            "voucher_code": draft.voucher_code,
            "voucher_error": draft.voucher_error,
            "total": draft.total,
            "budget": draft.budget,
            "within_budget": draft.within_budget,
            "budget_difference": draft.budget_difference,
            "has_stock_issues": draft.has_stock_issues,
            "can_confirm": draft.can_confirm,
            "alternatives": [a.model_dump() for a in draft.alternatives],
            "note": (
                "Order draft saved in awaiting_confirmation state. "
                "Ask the customer to explicitly confirm before placing the order."
            ),
        },
        draft,
    )


def _tool_create_order_confirmed(
    args: CreateOrderArgs,
    *,
    current_user: dict[str, Any],
    payment_status: PaymentStatus,
    notes: str | None,
    confirmed: bool,
    db: Database,
) -> dict[str, Any]:
    if not confirmed:
        return {
            "error": "confirmation_required",
            "message": (
                "SAFETY BLOCK: Orders cannot be created autonomously during chat. "
                "Present the summary from calculate_bill() and wait for the customer "
                "to click 'Confirm Order' explicitly."
            ),
        }

    order_req = OrderCreateRequest(
        items=[OrderItemRequest(menu_item_id=i.item_id, quantity=i.quantity, notes=i.notes) for i in args.items],
        payment_status=payment_status,
        source=OrderSource.AI_AGENT,
        notes=notes,
    )
    created = order_service.create_order(order_req, current_user=current_user, db=db)
    return created.model_dump(mode="json")


def _tool_get_order_status(
    args: GetOrderStatusArgs,
    *,
    current_user: dict[str, Any],
    db: Database,
) -> dict[str, Any]:
    order = order_service.get_order_for_user(args.order_id, current_user=current_user, db=db)
    return {
        "order_id": order.id,
        "order_number": order.order_number,
        "status": order.status.value,
        "cancellation_status": order.cancellation_status.value,
        "order_type": order.order_type.value,
        "table_number": order.table_number,
        "total": order.total,
        "discount_amount": order.discount_amount,
        "voucher_code": order.voucher_code,
        "currency": order.currency,
        "items": [i.model_dump() for i in order.items],
        "notes": order.notes,
        "updated_at": order.updated_at.isoformat(),
    }


def _tool_get_sales_report(args: GetSalesReportArgs, db: Database) -> dict[str, Any]:
    if args.period == "daily":
        return report_service.get_daily_sales(days=args.limit_or_window, db=db).model_dump(mode="json")
    if args.period == "monthly":
        return report_service.get_monthly_sales(months=min(args.limit_or_window, 24), db=db).model_dump(mode="json")
    if args.period == "best_selling":
        rows = report_service.get_best_selling_items(limit=args.limit_or_window, db=db)
        return {"items": [r.model_dump(mode="json") for r in rows]}
    return report_service.get_total_orders_report(db=db).model_dump(mode="json")


def _tool_update_order_status(args: UpdateOrderStatusArgs, db: Database) -> dict[str, Any]:
    target = order_repo.get_order_by_number(args.order_id, db=db)
    resolved_id = str(target["_id"]) if target is not None else args.order_id
    updated = order_service.update_order_status(
        resolved_id,
        OrderStatusUpdateRequest(status=args.status, note=f"Updated via AI assistant to {args.status.value}"),
        db=db,
    )
    return {
        "order_id": updated.id,
        "order_number": updated.order_number,
        "status": updated.status.value,
        "updated_at": updated.updated_at.isoformat(),
    }


def execute_tool_call(
    *,
    tool_name: str,
    raw_args: dict[str, Any],
    current_user: dict[str, Any],
    session_id: str,
    db: Database,
    confirmed: bool = False,
    default_order_type: OrderType | None = None,
    default_table_number: str | None = None,
) -> tuple[dict[str, Any], OrderDraft | None, bool]:
    """Validate arguments, enforce role & confirmation gates, and execute a backend tool."""
    is_admin = current_user.get("role") == UserRole.ADMIN.value

    if tool_name in ADMIN_ONLY_TOOLS and not is_admin:
        return (
            {"error": "forbidden", "message": f"Tool '{tool_name}' requires administrator privileges."},
            None,
            False,
        )

    try:
        if tool_name == "get_menu":
            args = GetMenuArgs.model_validate(raw_args)
            return _tool_get_menu(args, db), None, True

        if tool_name == "check_stock":
            args = CheckStockArgs.model_validate(raw_args)
            return _tool_check_stock(args, db), None, True

        if tool_name == "get_available_vouchers":
            GetAvailableVouchersArgs.model_validate(raw_args)
            return _tool_get_available_vouchers(db), None, True

        if tool_name == "get_active_deals":
            GetActiveDealsArgs.model_validate(raw_args)
            return _tool_get_active_deals(db), None, True

        if tool_name == "calculate_bill":
            args = CalculateBillArgs.model_validate(raw_args)
            payload, draft = _tool_calculate_bill(
                args,
                session_id=session_id,
                current_user=current_user,
                default_order_type=default_order_type,
                default_table_number=default_table_number,
                db=db,
            )
            return payload, draft, True

        if tool_name == "create_order":
            args = CreateOrderArgs.model_validate(raw_args)
            payload = _tool_create_order_confirmed(
                args,
                current_user=current_user,
                payment_status=PaymentStatus.CASH_ON_PICKUP,
                notes=None,
                confirmed=confirmed,
                db=db,
            )
            return payload, None, "error" not in payload

        if tool_name == "get_order_status":
            args = GetOrderStatusArgs.model_validate(raw_args)
            return _tool_get_order_status(args, current_user=current_user, db=db), None, True

        if tool_name == "get_sales_report":
            args = GetSalesReportArgs.model_validate(raw_args)
            return _tool_get_sales_report(args, db), None, True

        if tool_name == "update_order_status":
            args = UpdateOrderStatusArgs.model_validate(raw_args)
            return _tool_update_order_status(args, db), None, True

        return (
            {"error": "unknown_tool", "message": f"Tool '{tool_name}' is not supported."},
            None,
            False,
        )
    except PydanticValidationError as exc:
        return (
            {
                "error": "invalid_arguments",
                "message": f"Invalid arguments for '{tool_name}'.",
                "details": exc.errors(include_url=False),
            },
            None,
            False,
        )
    except (NotFoundError, ConflictError, InsufficientStockError, ValidationError, AuthorizationError) as exc:
        return (
            {"error": type(exc).__name__, "message": str(exc)},
            None,
            False,
        )
