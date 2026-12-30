"""PyMongo repository for `feedback` (order reviews, food ratings, AI chat feedback)."""

from __future__ import annotations

from typing import Any

from bson import ObjectId
from pymongo import DESCENDING
from pymongo.database import Database
from pymongo.errors import DuplicateKeyError

from app.core.database import get_database
from app.utils.constants import CollectionName
from app.utils.exceptions import ConflictError
from app.utils.helpers import utc_now


def _col(db: Database | None = None):
    return (db if db is not None else get_database())[CollectionName.FEEDBACK.value]


def create_feedback(
    *,
    feedback_type: str,
    customer_id: ObjectId,
    customer_name: str,
    customer_email: str | None,
    rating: int,
    order_id: ObjectId | None = None,
    order_number: str | None = None,
    session_id: str | None = None,
    message_snippet: str | None = None,
    helpful: bool | None = None,
    food_ratings: list[dict[str, Any]] | None = None,
    comment: str | None = None,
    db: Database | None = None,
) -> dict[str, Any]:
    doc: dict[str, Any] = {
        "feedback_type": feedback_type,
        "customer_id": customer_id,
        "customer_name": customer_name,
        "customer_email": customer_email,
        "order_id": order_id,
        "order_number": order_number,
        "session_id": session_id,
        "message_snippet": message_snippet,
        "rating": int(rating),
        "helpful": helpful,
        "food_ratings": food_ratings or [],
        "comment": comment.strip() if comment and comment.strip() else None,
        "created_at": utc_now(),
    }
    try:
        res = _col(db).insert_one(doc)
    except DuplicateKeyError as exc:
        raise ConflictError("You have already reviewed this order.") from exc
    doc["_id"] = res.inserted_id
    return doc


def get_by_order_id(order_id: ObjectId, db: Database | None = None) -> dict[str, Any] | None:
    return _col(db).find_one({"feedback_type": "order", "order_id": order_id})


def list_customer_order_feedback(customer_id: ObjectId, db: Database | None = None) -> list[dict[str, Any]]:
    return list(
        _col(db)
        .find({"feedback_type": "order", "customer_id": customer_id})
        .sort("created_at", DESCENDING)
    )


def list_all_feedback(
    *,
    feedback_type: str | None = None,
    limit: int = 100,
    db: Database | None = None,
) -> list[dict[str, Any]]:
    query: dict[str, Any] = {}
    if feedback_type in {"order", "ai_chat"}:
        query["feedback_type"] = feedback_type
    return list(_col(db).find(query).sort("created_at", DESCENDING).limit(limit))
