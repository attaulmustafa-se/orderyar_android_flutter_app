"""PyMongo repository for `cancellation_requests`."""

from typing import Any

from bson import ObjectId
from pymongo import DESCENDING, ReturnDocument
from pymongo.collection import Collection
from pymongo.database import Database
from pymongo.errors import DuplicateKeyError

from app.core.database import get_database
from app.utils.constants import CancellationRequestStatus, CollectionName, OrderStatus
from app.utils.exceptions import ConflictError
from app.utils.helpers import to_object_id, utc_now


def _col(db: Database | None = None) -> Collection[dict[str, Any]]:
    return (db if db is not None else get_database())[CollectionName.CANCELLATION_REQUESTS.value]


def create_request(
    *,
    order_id: ObjectId,
    order_number: str,
    customer_id: ObjectId,
    customer_name: str,
    customer_email: str | None,
    order_amount: float,
    currency: str,
    order_status_at_request: OrderStatus,
    reason: str,
    custom_reason: str | None,
    db: Database | None = None,
) -> dict[str, Any]:
    now = utc_now()
    doc: dict[str, Any] = {
        "order_id": order_id,
        "order_number": order_number,
        "customer_id": customer_id,
        "customer_name": customer_name,
        "customer_email": customer_email,
        "order_amount": round(float(order_amount), 2),
        "currency": currency,
        "order_status_at_request": order_status_at_request.value,
        "reason": reason.strip(),
        "custom_reason": custom_reason.strip() if custom_reason and custom_reason.strip() else None,
        "status": CancellationRequestStatus.PENDING_APPROVAL.value,
        "admin_note": None,
        "reviewed_by_id": None,
        "reviewed_by_name": None,
        "reviewed_at": None,
        "stock_restored": False,
        "created_at": now,
        "updated_at": now,
    }
    try:
        result = _col(db).insert_one(doc)
    except DuplicateKeyError as exc:
        raise ConflictError("A cancellation request for this order is already pending approval.") from exc
    doc["_id"] = result.inserted_id
    return doc


def get_by_id(request_id: str | ObjectId, db: Database | None = None) -> dict[str, Any] | None:
    return _col(db).find_one({"_id": to_object_id(request_id, "request_id")})


def get_latest_for_order(order_id: ObjectId, db: Database | None = None) -> dict[str, Any] | None:
    return _col(db).find_one({"order_id": order_id}, sort=[("created_at", DESCENDING)])


def list_requests(
    *,
    customer_id: ObjectId | None = None,
    status: CancellationRequestStatus | None = None,
    limit: int = 100,
    db: Database | None = None,
) -> list[dict[str, Any]]:
    query: dict[str, Any] = {}
    if customer_id is not None:
        query["customer_id"] = customer_id
    if status is not None:
        query["status"] = status.value
    return list(_col(db).find(query).sort("created_at", DESCENDING).limit(limit))


def transition_pending_request_atomic(
    request_id: str | ObjectId,
    *,
    new_status: CancellationRequestStatus,
    admin_id: ObjectId,
    admin_name: str,
    admin_note: str | None = None,
    db: Database | None = None,
) -> dict[str, Any] | None:
    """Atomically move a Pending Approval request to Approved or Rejected (guards concurrent admins)."""
    now = utc_now()
    return _col(db).find_one_and_update(
        {
            "_id": to_object_id(request_id, "request_id"),
            "status": CancellationRequestStatus.PENDING_APPROVAL.value,
        },
        {
            "$set": {
                "status": new_status.value,
                "admin_note": admin_note.strip() if admin_note and admin_note.strip() else None,
                "reviewed_by_id": admin_id,
                "reviewed_by_name": admin_name,
                "reviewed_at": now,
                "updated_at": now,
            }
        },
        return_document=ReturnDocument.AFTER,
    )


def mark_stock_restored(request_id: ObjectId, db: Database | None = None) -> None:
    _col(db).update_one(
        {"_id": request_id},
        {"$set": {"stock_restored": True, "updated_at": utc_now()}},
    )
