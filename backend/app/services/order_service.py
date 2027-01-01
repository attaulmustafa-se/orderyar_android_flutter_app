"""Order creation, backend-authoritative billing, vouchers, QR/table binding, and stock rollback."""

from collections import defaultdict
from datetime import datetime, timezone
import secrets
from typing import Any

from bson import ObjectId
from bson.errors import InvalidId
from pymongo.database import Database

from app.core.config import settings
from app.core.security import AuthorizationError
from app.models.order import (
    DeliveryLocation,
    OrderCreateRequest,
    OrderCustomerSnapshot,
    OrderItemSnapshot,
    OrderResponse,
    OrderStatusHistoryEntry,
    OrderStatusUpdateRequest,
)
from app.repositories import inventory_repo, menu_repo, order_repo, voucher_repo
from app.services import audit_service, billing_service, notification_service, qr_service, voucher_service
from app.utils.constants import (
    CancellationRequestStatus,
    OrderSource,
    OrderStatus,
    OrderType,
    PaymentStatus,
    UserRole,
    VALID_ORDER_TRANSITIONS,
)
from app.utils.exceptions import ConflictError, NotFoundError, ValidationError


def to_order_response(doc: dict[str, Any]) -> OrderResponse:
    raw_order_type = doc.get("order_type", OrderType.TAKEAWAY.value)
    raw_cancel_status = doc.get("cancellation_status", CancellationRequestStatus.NO_REQUEST.value)
    return OrderResponse(
        id=str(doc["_id"]),
        order_number=doc["order_number"],
        customer_id=str(doc["customer_id"]) if doc.get("customer_id") else None,
        customer=OrderCustomerSnapshot(**doc["customer"]),
        items=[
            OrderItemSnapshot(
                menu_item_id=str(item["menu_item_id"]),
                name=item["name"],
                unit_price=float(item["unit_price"]),
                quantity=int(item["quantity"]),
                line_total=float(item["line_total"]),
                notes=item.get("notes"),
                selected_addons=list(item.get("selected_addons") or []),
            )
            for item in doc["items"]
        ],
        subtotal=float(doc["subtotal"]),
        delivery_fee=float(doc.get("delivery_fee", 0.0)),
        tax_rate=float(doc["tax_rate"]),
        tax_amount=float(doc["tax_amount"]),
        discount_amount=float(doc.get("discount_amount", 0.0)),
        voucher_code=doc.get("voucher_code"),
        total=float(doc["total"]),
        currency=doc.get("currency", settings.default_currency),
        payment_status=PaymentStatus(doc["payment_status"]),
        status=OrderStatus(doc["status"]),
        source=OrderSource(doc["source"]),
        order_type=OrderType(raw_order_type),
        table_number=doc.get("table_number"),
        qr_token=doc.get("qr_token"),
        cancellation_status=CancellationRequestStatus(raw_cancel_status),
        notes=doc.get("notes"),
        delivery_location=DeliveryLocation(**doc["delivery_location"]) if doc.get("delivery_location") else None,
        estimated_minutes=doc.get("estimated_minutes"),
        status_history=[
            OrderStatusHistoryEntry(
                status=OrderStatus(entry["status"]),
                changed_at=entry["changed_at"],
                note=entry.get("note"),
            )
            for entry in doc.get("status_history", [])
        ],
        created_at=doc["created_at"],
        updated_at=doc["updated_at"],
    )


def _generate_order_number() -> str:
    stamp = datetime.now(timezone.utc).strftime("%Y%m%d")
    suffix = secrets.token_hex(3).upper()
    return f"ORD-{stamp}-{suffix}"


def _consolidate_items(payload: OrderCreateRequest) -> list[dict[str, Any]]:
    """Merge duplicate menu_item_id lines while preserving combined notes and selected addons."""
    merged_qty: dict[str, int] = defaultdict(int)
    merged_notes: dict[str, list[str]] = defaultdict(list)
    merged_addons: dict[str, list[dict[str, str]]] = defaultdict(list)
    seen_addons: dict[str, set[tuple[str, str]]] = defaultdict(set)
    for item in payload.items:
        merged_qty[item.menu_item_id] += int(item.quantity)
        if item.notes and item.notes.strip():
            merged_notes[item.menu_item_id].append(item.notes.strip()[:200])
        for addon in item.selected_addons or []:
            key = (addon.group_name.strip().lower(), addon.option_name.strip().lower())
            if key[0] and key[1] and key not in seen_addons[item.menu_item_id]:
                seen_addons[item.menu_item_id].add(key)
                merged_addons[item.menu_item_id].append(
                    {"group_name": addon.group_name.strip(), "option_name": addon.option_name.strip()}
                )
    return [
        {
            "menu_item_id": item_id,
            "quantity": qty,
            "notes": "; ".join(merged_notes[item_id])[:200] if merged_notes.get(item_id) else None,
            "selected_addons": merged_addons.get(item_id, []),
        }
        for item_id, qty in merged_qty.items()
    ]


def create_order(
    payload: OrderCreateRequest,
    current_user: dict[str, Any],
    db: Database | None = None,
) -> OrderResponse:
    """Create an order using strictly MongoDB prices, deterministic billing,
    optional QR/table verification, atomic voucher redemption, and atomic stock deduction.
    """
    consolidated = _consolidate_items(payload)

    # 1. Verify optional QR code token (never trust arbitrary spoofed QR tokens)
    resolved_order_type = payload.order_type
    resolved_table_number = payload.table_number.strip() if payload.table_number else None
    resolved_qr_token: str | None = None
    resolved_source = payload.source
    if payload.qr_token and payload.qr_token.strip():
        qr_info = qr_service.resolve_qr_payload(payload.qr_token, increment_scan=False, db=db)
        resolved_qr_token = qr_info.token
        if qr_info.table_number:
            resolved_table_number = qr_info.table_number
            resolved_order_type = OrderType.DINE_IN
        if resolved_source == OrderSource.CART:
            resolved_source = OrderSource.QR

    # 2. Verify every item exists and is currently marked available in MongoDB
    max_prep = 12
    for entry in consolidated:
        live = menu_repo.get_live_price_and_stock(entry["menu_item_id"], db=db)
        if live is None:
            raise NotFoundError(f"Menu item '{entry['menu_item_id']}' not found.")
        if not bool(live.get("is_available", False)):
            raise ConflictError(f"Menu item '{live['name']}' is currently unavailable.")
        max_prep = max(max_prep, int(live.get("prep_time_minutes") or 12))
    # Estimated total minutes (prep + dispatch buffer for delivery)
    eta_minutes = max_prep + (18 if resolved_order_type == OrderType.DELIVERY else 6 if resolved_order_type == OrderType.DINE_IN else 4)
    loc_dict = payload.delivery_location.model_dump() if payload.delivery_location else None

    # 3. Validate optional voucher against base live subtotal
    voucher_doc: dict[str, Any] | None = None
    if payload.voucher_code and payload.voucher_code.strip():
        base_bill = billing_service.calculate_order_bill(
            requested_items=consolidated,
            order_type=resolved_order_type,
            voucher=None,
            db=db,
        )
        voucher_doc = voucher_service.check_voucher_eligibility(
            code=payload.voucher_code,
            subtotal=base_bill["subtotal"],
            order_type=resolved_order_type,
            customer_id=current_user["_id"],
            db=db,
        )

    # 4. Atomically reserve voucher usage (guards concurrent over-redemption)
    reserved_voucher_id: ObjectId | None = None
    if voucher_doc is not None:
        reserved = voucher_repo.reserve_voucher_usage_atomic(voucher_doc["_id"], db=db)
        if reserved is None:
            raise ConflictError(f"Voucher '{voucher_doc['code']}' has reached its usage limit.")
        reserved_voucher_id = voucher_doc["_id"]

    # 5. Compute final bill deterministically
    decremented: list[tuple[str, int]] = []
    redemption_id: ObjectId | None = None
    try:
        bill = billing_service.calculate_order_bill(
            requested_items=consolidated,
            order_type=resolved_order_type,
            voucher=voucher_doc,
            db=db,
        )

        # 6. Atomically decrement stock (with compensating rollback on failure)
        for entry in consolidated:
            inventory_repo.decrement_stock_atomic(
                entry["menu_item_id"],
                entry["quantity"],
                db=db,
            )
            decremented.append((entry["menu_item_id"], entry["quantity"]))

        # 7. Insert order document
        order_number = _generate_order_number()
        doc = order_repo.create_order(
            order_number=order_number,
            customer_id=current_user["_id"],
            customer_name=current_user["name"],
            customer_email=current_user.get("email"),
            customer_phone=current_user.get("phone"),
            requested_items=consolidated,
            tax_rate=bill["tax_rate"],
            delivery_fee=bill["delivery_fee"],
            discount_amount=bill["discount_amount"],
            voucher_code=bill["voucher_code"],
            voucher_id=bill["voucher_id"],
            currency=bill["currency"],
            payment_status=payload.payment_status,
            status=OrderStatus.PENDING,
            source=resolved_source,
            order_type=resolved_order_type,
            table_number=resolved_table_number,
            qr_token=resolved_qr_token,
            notes=payload.notes,
            delivery_location=loc_dict,
            estimated_minutes=eta_minutes,
            precomputed_bill=bill,
            db=db,
        )

        if reserved_voucher_id is not None and voucher_doc is not None:
            redemption = voucher_repo.record_redemption(
                voucher_id=reserved_voucher_id,
                voucher_code=voucher_doc["code"],
                customer_id=current_user["_id"],
                order_id=doc["_id"],
                order_number=order_number,
                discount_amount=bill["discount_amount"],
                db=db,
            )
            redemption_id = redemption["_id"]
    except Exception:
        for item_id, qty in decremented:
            try:
                inventory_repo.increment_stock_atomic(item_id, qty, db=db)
            except Exception:
                pass
        if redemption_id is not None:
            try:
                voucher_repo.delete_redemption(redemption_id, db=db)
            except Exception:
                pass
        if reserved_voucher_id is not None:
            try:
                voucher_repo.release_voucher_usage_atomic(reserved_voucher_id, db=db)
            except Exception:
                pass
        raise

    table_part = f" (Table {resolved_table_number})" if resolved_table_number else ""
    audit_service.log_event(
        module="orders",
        action="order.created",
        summary=(
            f"Order {order_number} placed by {current_user['name']}{table_part} — "
            f"Rs. {float(doc['total']):,.0f} ({resolved_order_type.value})"
        ),
        actor=current_user,
        entity_type="order",
        entity_id=order_number,
        details={
            "total": float(doc["total"]),
            "source": resolved_source.value,
            "order_type": resolved_order_type.value,
            "table_number": resolved_table_number,
            "voucher_code": bill.get("voucher_code"),
        },
        db=db,
    )
    notification_service.notify_order_event(
        user_id=current_user.get("_id"),
        order_number=order_number,
        status_value=OrderStatus.PENDING.value,
        total_pkr=float(doc["total"]),
        db=db,
    )
    return to_order_response(doc)


def get_customer_orders(
    current_user: dict[str, Any],
    limit: int = 50,
    search: str | None = None,
    db: Database | None = None,
) -> list[OrderResponse]:
    docs = order_repo.list_orders(customer_id=current_user["_id"], limit=limit, db=db)
    if search and search.strip():
        q = search.strip().lower()
        docs = [
            d for d in docs
            if q in str(d.get("order_number", "")).lower()
            or any(q in str(it.get("name", "")).lower() for it in (d.get("items") or []))
            or q in str(d.get("status", "")).lower()
        ]
    return [to_order_response(doc) for doc in docs]


def get_all_orders(
    status_filter: OrderStatus | None = None,
    limit: int = 100,
    db: Database | None = None,
) -> list[OrderResponse]:
    docs = order_repo.list_orders(status=status_filter, limit=limit, db=db)
    return [to_order_response(doc) for doc in docs]


def get_order_for_user(
    order_ref: str,
    current_user: dict[str, Any],
    db: Database | None = None,
) -> OrderResponse:
    """Fetch an order by ObjectId or order_number, enforcing ownership for customers."""
    doc: dict[str, Any] | None = None
    try:
        ObjectId(order_ref)
        doc = order_repo.get_order_by_id(order_ref, db=db)
    except (InvalidId, ValidationError):
        doc = order_repo.get_order_by_number(order_ref, db=db)

    if doc is None:
        raise NotFoundError(f"Order '{order_ref}' not found.")

    is_admin = current_user.get("role") == UserRole.ADMIN.value
    is_owner = doc.get("customer_id") == current_user["_id"]
    if not is_admin and not is_owner:
        raise AuthorizationError("You do not have permission to view this order.")

    return to_order_response(doc)


def update_order_status(
    order_id: str,
    payload: OrderStatusUpdateRequest,
    db: Database | None = None,
    actor: dict[str, Any] | None = None,
) -> OrderResponse:
    """Advance an order strictly along Pending -> Preparing -> Ready -> Completed.

    Cancellation is exclusively controlled through the admin cancellation-request
    approval workflow so stock is restored safely and audited.
    """
    existing = order_repo.get_order_by_id(order_id, db=db)
    if existing is None:
        raise NotFoundError(f"Order '{order_id}' not found.")

    current_status = OrderStatus(existing["status"])
    target_status = payload.status
    if target_status == current_status:
        return to_order_response(existing)

    if target_status == OrderStatus.CANCELLED:
        raise ConflictError(
            "Orders can only be cancelled through the Cancellation Requests approval workflow."
        )

    allowed = VALID_ORDER_TRANSITIONS.get(current_status, set())
    if target_status not in allowed:
        allowed_labels = ", ".join(s.value for s in allowed) or "none (terminal state)"
        raise ConflictError(
            f"Invalid status transition from '{current_status.value}' to '{target_status.value}'. "
            f"Allowed next status: {allowed_labels}."
        )

    updated = order_repo.update_order_status(
        order_id,
        new_status=target_status,
        note=payload.note,
        db=db,
    )
    audit_service.log_event(
        module="orders",
        action="order.status_changed",
        summary=f"Order {existing['order_number']} status changed: {current_status.value} -> {target_status.value}",
        actor=actor,
        entity_type="order",
        entity_id=existing["order_number"],
        details={"from_status": current_status.value, "to_status": target_status.value},
        db=db,
    )
    notification_service.notify_order_event(
        user_id=existing.get("customer_id"),
        order_number=existing["order_number"],
        status_value=target_status.value,
        total_pkr=float(existing.get("total", 0.0)),
        db=db,
    )
    return to_order_response(updated)
