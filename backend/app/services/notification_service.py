"""Service for creating & reading order-tracking, loyalty, and marketing notifications."""

from __future__ import annotations

from typing import Any

from pymongo import DESCENDING
from pymongo.database import Database

from app.core.database import get_database
from app.models.notification import NotificationBroadcastRequest, NotificationResponse
from app.services import audit_service
from app.utils.constants import CollectionName, UserRole
from app.utils.helpers import to_object_id, utc_now


def _col(db: Database | None = None):
    return (db if db is not None else get_database())[CollectionName.NOTIFICATIONS.value]


def _to_response(doc: dict[str, Any]) -> NotificationResponse:
    return NotificationResponse(
        id=str(doc["_id"]),
        user_id=str(doc["user_id"]) if doc.get("user_id") else None,
        title=doc["title"],
        body=doc["body"],
        kind=doc.get("kind", "system"),
        order_number=doc.get("order_number"),
        promo_code=doc.get("promo_code"),
        is_read=bool(doc.get("is_read", False)),
        created_at=doc["created_at"],
    )


def notify_user(
    *,
    user_id: Any,
    title: str,
    body: str,
    kind: str = "order",
    order_number: str | None = None,
    promo_code: str | None = None,
    db: Database | None = None,
) -> None:
    """Create a persistent notification for a single user (non-fatal helper)."""
    if not user_id:
        return
    try:
        oid = to_object_id(str(user_id), "user_id") if not hasattr(user_id, "binary") else user_id
        _col(db).insert_one(
            {
                "user_id": oid,
                "title": title[:120],
                "body": body[:450],
                "kind": kind,
                "order_number": order_number,
                "promo_code": promo_code,
                "is_read": False,
                "created_at": utc_now(),
            }
        )
    except Exception:
        # Notifications must never break order creation or transitions.
        pass


def notify_order_event(
    *,
    user_id: Any,
    order_number: str,
    status_value: str,
    total_pkr: float | None = None,
    db: Database | None = None,
) -> None:
    """Dispatch clear order-tracking notifications for lifecycle changes."""
    messages = {
        "Pending": (
            f"Order {order_number} Received",
            f"We've received your order{f' (Rs. {total_pkr:,.0f})' if total_pkr else ''}. Our kitchen will start preparing it shortly!",
        ),
        "Preparing": (
            f"Cooking {order_number}",
            "Our chefs have started preparing your fresh meal right now.",
        ),
        "Ready": (
            f"Order {order_number} is Ready!",
            "Your order is freshly packed and ready for pickup or rider dispatch.",
        ),
        "Completed": (
            f"Enjoy Your Meal! ({order_number})",
            "Your order is completed. Thank you for choosing Orderyar — rate your food to help us improve!",
        ),
        "Cancelled": (
            f"Order {order_number} Cancelled",
            "Your cancellation request was approved by the restaurant team.",
        ),
    }
    title, body = messages.get(
        status_value,
        (f"Update on {order_number}", f"Status changed to {status_value}."),
    )
    notify_user(user_id=user_id, title=title, body=body, kind="order", order_number=order_number, db=db)

    # Automatic loyalty milestone nudge on every 3rd completed order
    if status_value == "Completed" and user_id:
        try:
            oid = to_object_id(str(user_id), "user_id") if not hasattr(user_id, "binary") else user_id
            done_count = (db if db is not None else get_database())[CollectionName.ORDERS.value].count_documents(
                {"customer_id": oid, "status": "Completed"}
            )
            if done_count >= 3 and done_count % 3 == 0:
                notify_user(
                    user_id=oid,
                    title="Loyalty Reward Unlocked!",
                    body=f"You've completed {done_count} Orderyar orders! Check our Home vouchers carousel for exclusive savings on your next feast.",
                    kind="loyalty",
                    db=db,
                )
        except Exception:
            pass


def list_for_user(user_id: Any, limit: int = 50, db: Database | None = None) -> list[NotificationResponse]:
    oid = to_object_id(str(user_id), "user_id") if not hasattr(user_id, "binary") else user_id
    docs = list(_col(db).find({"user_id": oid}).sort("created_at", DESCENDING).limit(min(limit, 100)))
    return [_to_response(d) for d in docs]


def unread_count(user_id: Any, db: Database | None = None) -> int:
    oid = to_object_id(str(user_id), "user_id") if not hasattr(user_id, "binary") else user_id
    return int(_col(db).count_documents({"user_id": oid, "is_read": False}))


def mark_read(notification_id: str, user_id: Any, db: Database | None = None) -> bool:
    oid = to_object_id(str(user_id), "user_id") if not hasattr(user_id, "binary") else user_id
    nid = to_object_id(notification_id, "notification_id")
    res = _col(db).update_one({"_id": nid, "user_id": oid}, {"$set": {"is_read": True}})
    return res.matched_count == 1


def mark_all_read(user_id: Any, db: Database | None = None) -> int:
    oid = to_object_id(str(user_id), "user_id") if not hasattr(user_id, "binary") else user_id
    res = _col(db).update_many({"user_id": oid, "is_read": False}, {"$set": {"is_read": True}})
    return int(res.modified_count)


def broadcast_campaign(
    payload: NotificationBroadcastRequest,
    *,
    admin: dict[str, Any],
    db: Database | None = None,
) -> dict[str, Any]:
    """Send a marketing/loyalty notification to all customer accounts."""
    database = db if db is not None else get_database()
    customers = list(
        database[CollectionName.USERS.value].find(
            {"role": UserRole.CUSTOMER.value, "is_active": True},
            {"_id": 1},
        )
    )
    now = utc_now()
    promo = payload.promo_code.strip().upper() if payload.promo_code and payload.promo_code.strip() else None
    docs = [
        {
            "user_id": c["_id"],
            "title": payload.title.strip(),
            "body": payload.body.strip(),
            "kind": payload.kind,
            "order_number": None,
            "promo_code": promo,
            "is_read": False,
            "broadcast": True,
            "created_at": now,
        }
        for c in customers
    ]
    if docs:
        database[CollectionName.NOTIFICATIONS.value].insert_many(docs)

    audit_service.log_event(
        module="notifications",
        action="notification.broadcast",
        summary=f"Sent {payload.kind} notification '{payload.title.strip()}' to {len(docs)} customer(s)",
        actor=admin,
        entity_type="notification",
        entity_id=payload.title.strip()[:40],
        details={"kind": payload.kind, "promo_code": promo, "sent_count": len(docs)},
        db=database,
    )
    return {
        "sent_count": len(docs),
        "title": payload.title.strip(),
        "kind": payload.kind,
        "created_at": now,
    }


def list_recent_campaigns(limit: int = 20, db: Database | None = None) -> list[dict[str, Any]]:
    database = db if db is not None else get_database()
    pipeline = [
        {"$match": {"broadcast": True}},
        {
            "$group": {
                "_id": {"title": "$title", "body": "$body", "kind": "$kind", "promo_code": "$promo_code", "created_at": "$created_at"},
                "recipients": {"$sum": 1},
            }
        },
        {"$sort": {"_id.created_at": -1}},
        {"$limit": limit},
    ]
    rows = list(database[CollectionName.NOTIFICATIONS.value].aggregate(pipeline))
    return [
        {
            "title": r["_id"]["title"],
            "body": r["_id"]["body"],
            "kind": r["_id"]["kind"],
            "promo_code": r["_id"].get("promo_code"),
            "created_at": r["_id"]["created_at"].isoformat(),
            "recipients": int(r["recipients"]),
        }
        for r in rows
    ]
