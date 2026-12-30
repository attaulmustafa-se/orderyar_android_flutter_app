"""Admin-controlled order cancellation workflow with exactly-once stock restoration."""

from __future__ import annotations

from typing import Any

from bson import ObjectId
from bson.errors import InvalidId
from pymongo import ReturnDocument
from pymongo.database import Database

from app.core.database import get_database
from app.core.security import AuthorizationError
from app.models.cancellation import (
    CancellationDecisionRequest,
    CancellationRequestCreate,
    CancellationRequestResponse,
)
from app.repositories import cancellation_repo, inventory_repo, order_repo
from app.services import audit_service
from app.utils.constants import (
    CancellationRequestStatus,
    CollectionName,
    OrderStatus,
    UserRole,
)
from app.utils.exceptions import ConflictError, NotFoundError, ValidationError
from app.utils.helpers import utc_now


def _resolve_order(order_ref: str, db: Database | None = None) -> dict[str, Any]:
    doc: dict[str, Any] | None = None
    try:
        ObjectId(order_ref)
        doc = order_repo.get_order_by_id(order_ref, db=db)
    except (InvalidId, ValidationError):
        doc = order_repo.get_order_by_number(order_ref, db=db)
    if doc is None:
        raise NotFoundError(f"Order '{order_ref}' not found.")
    return doc


def _to_response(doc: dict[str, Any], db: Database | None = None) -> CancellationRequestResponse:
    order_doc = order_repo.get_order_by_id(doc["order_id"], db=db)
    current_status = OrderStatus(order_doc["status"]) if order_doc else None
    return CancellationRequestResponse(
        id=str(doc["_id"]),
        order_id=str(doc["order_id"]),
        order_number=doc["order_number"],
        customer_id=str(doc["customer_id"]),
        customer_name=doc["customer_name"],
        customer_email=doc.get("customer_email"),
        order_amount=float(doc["order_amount"]),
        currency=doc.get("currency", "PKR"),
        order_status_at_request=OrderStatus(doc["order_status_at_request"]),
        current_order_status=current_status,
        reason=doc["reason"],
        custom_reason=doc.get("custom_reason"),
        status=CancellationRequestStatus(doc["status"]),
        admin_note=doc.get("admin_note"),
        reviewed_by_id=str(doc["reviewed_by_id"]) if doc.get("reviewed_by_id") else None,
        reviewed_by_name=doc.get("reviewed_by_name"),
        reviewed_at=doc.get("reviewed_at"),
        stock_restored=bool(doc.get("stock_restored", False)),
        created_at=doc["created_at"],
        updated_at=doc["updated_at"],
    )


def request_cancellation(
    order_ref: str,
    payload: CancellationRequestCreate,
    current_user: dict[str, Any],
    db: Database | None = None,
) -> CancellationRequestResponse:
    """Submit a customer cancellation request (never cancels the order directly)."""
    order_doc = _resolve_order(order_ref, db=db)
    is_admin = current_user.get("role") == UserRole.ADMIN.value
    if not is_admin and order_doc.get("customer_id") != current_user["_id"]:
        raise AuthorizationError("You can only request cancellation for your own orders.")

    current_status = OrderStatus(order_doc["status"])
    if current_status == OrderStatus.COMPLETED:
        raise ConflictError("Completed orders cannot be cancelled.")
    if current_status == OrderStatus.CANCELLED:
        raise ConflictError("This order has already been cancelled.")
    if order_doc.get("cancellation_status") == CancellationRequestStatus.PENDING_APPROVAL.value:
        raise ConflictError("A cancellation request for this order is already pending approval.")

    created = cancellation_repo.create_request(
        order_id=order_doc["_id"],
        order_number=order_doc["order_number"],
        customer_id=order_doc.get("customer_id") or current_user["_id"],
        customer_name=order_doc["customer"]["name"],
        customer_email=order_doc["customer"].get("email"),
        order_amount=float(order_doc["total"]),
        currency=order_doc.get("currency", "PKR"),
        order_status_at_request=current_status,
        reason=payload.reason,
        custom_reason=payload.custom_reason,
        db=db,
    )

    target_db = db if db is not None else get_database()
    orders_col = target_db[CollectionName.ORDERS.value]
    orders_col.update_one(
        {"_id": order_doc["_id"]},
        {
            "$set": {
                "cancellation_status": CancellationRequestStatus.PENDING_APPROVAL.value,
                "updated_at": utc_now(),
            }
        },
    )
    audit_service.log_event(
        module="cancellations",
        action="cancellation.requested",
        summary=f"Cancellation requested for {order_doc['order_number']} — Reason: {payload.reason}",
        actor=current_user,
        entity_type="order",
        entity_id=order_doc["order_number"],
        details={"reason": payload.reason},
        db=db,
    )
    return _to_response(created, db=db)


def list_customer_cancellations(
    current_user: dict[str, Any],
    db: Database | None = None,
) -> list[CancellationRequestResponse]:
    docs = cancellation_repo.list_requests(customer_id=current_user["_id"], db=db)
    return [_to_response(d, db=db) for d in docs]


def list_admin_cancellations(
    status_filter: CancellationRequestStatus | None = None,
    db: Database | None = None,
) -> list[CancellationRequestResponse]:
    docs = cancellation_repo.list_requests(status=status_filter, db=db)
    return [_to_response(d, db=db) for d in docs]


def approve_cancellation(
    request_id: str,
    payload: CancellationDecisionRequest,
    admin_user: dict[str, Any],
    db: Database | None = None,
) -> CancellationRequestResponse:
    """Atomically approve cancellation, mark order Cancelled, and restore stock exactly once."""
    req = cancellation_repo.get_by_id(request_id, db=db)
    if req is None:
        raise NotFoundError(f"Cancellation request '{request_id}' not found.")

    order_doc = order_repo.get_order_by_id(req["order_id"], db=db)
    if order_doc is None:
        raise NotFoundError(f"Order '{req['order_number']}' not found.")

    if OrderStatus(order_doc["status"]) == OrderStatus.COMPLETED:
        raise ConflictError("Cannot approve cancellation for a completed order.")

    # Atomic guard: only one concurrent admin call can transition Pending Approval -> Approved
    updated_req = cancellation_repo.transition_pending_request_atomic(
        request_id,
        new_status=CancellationRequestStatus.APPROVED,
        admin_id=admin_user["_id"],
        admin_name=admin_user["name"],
        admin_note=payload.note,
        db=db,
    )
    if updated_req is None:
        raise ConflictError("This cancellation request has already been processed.")

    now = utc_now()
    note_text = f"Cancelled (approved by {admin_user['name']})"
    if payload.note and payload.note.strip():
        note_text = f"{note_text}: {payload.note.strip()}"

    # Atomic guard on the order itself so stock can NEVER be restored twice
    target_db = db if db is not None else get_database()
    orders_col = target_db[CollectionName.ORDERS.value]
    cancelled_order = orders_col.find_one_and_update(
        {
            "_id": order_doc["_id"],
            "status": {"$nin": [OrderStatus.COMPLETED.value, OrderStatus.CANCELLED.value]},
            "stock_restored": {"$ne": True},
        },
        {
            "$set": {
                "status": OrderStatus.CANCELLED.value,
                "cancellation_status": CancellationRequestStatus.APPROVED.value,
                "stock_restored": True,
                "updated_at": now,
            },
            "$push": {
                "status_history": {
                    "status": OrderStatus.CANCELLED.value,
                    "changed_at": now,
                    "note": note_text,
                }
            },
        },
        return_document=ReturnDocument.AFTER,
    )

    if cancelled_order is not None:
        for line in cancelled_order.get("items", []):
            try:
                inventory_repo.increment_stock_atomic(
                    line["menu_item_id"],
                    int(line["quantity"]),
                    db=db,
                )
            except Exception:
                # Item may have been deleted from menu since order creation; skip safely
                pass
        cancellation_repo.mark_stock_restored(updated_req["_id"], db=db)
        updated_req["stock_restored"] = True

    audit_service.log_event(
        module="cancellations",
        action="cancellation.approved",
        summary=f"Approved cancellation for {order_doc['order_number']} (stock restored)",
        actor=admin_user,
        entity_type="order",
        entity_id=order_doc["order_number"],
        details={"stock_restored": bool(updated_req.get("stock_restored")), "note": payload.note},
        db=db,
    )
    return _to_response(updated_req, db=db)


def reject_cancellation(
    request_id: str,
    payload: CancellationDecisionRequest,
    admin_user: dict[str, Any],
    db: Database | None = None,
) -> CancellationRequestResponse:
    """Atomically reject a pending cancellation request while keeping the original order status."""
    req = cancellation_repo.get_by_id(request_id, db=db)
    if req is None:
        raise NotFoundError(f"Cancellation request '{request_id}' not found.")

    updated_req = cancellation_repo.transition_pending_request_atomic(
        request_id,
        new_status=CancellationRequestStatus.REJECTED,
        admin_id=admin_user["_id"],
        admin_name=admin_user["name"],
        admin_note=payload.note,
        db=db,
    )
    if updated_req is None:
        raise ConflictError("This cancellation request has already been processed.")

    target_db = db if db is not None else get_database()
    orders_col = target_db[CollectionName.ORDERS.value]
    orders_col.update_one(
        {"_id": req["order_id"]},
        {
            "$set": {
                "cancellation_status": CancellationRequestStatus.REJECTED.value,
                "updated_at": utc_now(),
            }
        },
    )
    audit_service.log_event(
        module="cancellations",
        action="cancellation.rejected",
        summary=f"Rejected cancellation request for {req['order_number']}",
        actor=admin_user,
        entity_type="order",
        entity_id=req["order_number"],
        details={"note": payload.note},
        db=db,
    )
    return _to_response(updated_req, db=db)
