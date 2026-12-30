"""PyMongo repository for AI agent sessions, drafts, and duplicate-order locking."""

from typing import Any

from pymongo import ReturnDocument
from pymongo.collection import Collection
from pymongo.database import Database

from app.core.database import get_database
from app.utils.exceptions import ConflictError, NotFoundError
from app.utils.helpers import to_object_id, utc_now

COLLECTION_NAME = "agent_sessions"


def _col(db: Database | None = None) -> Collection[dict[str, Any]]:
    return (db if db is not None else get_database())[COLLECTION_NAME]


def get_session(session_id: str, db: Database | None = None) -> dict[str, Any] | None:
    return _col(db).find_one({"session_id": session_id.strip()})


def get_or_create_session(
    session_id: str,
    user_id: str,
    db: Database | None = None,
) -> dict[str, Any]:
    now = utc_now()
    user_oid = to_object_id(user_id, "user_id")
    doc = _col(db).find_one_and_update(
        {"session_id": session_id.strip()},
        {
            "$setOnInsert": {
                "session_id": session_id.strip(),
                "user_id": user_oid,
                "messages": [],
                "active_draft": None,
                "confirmed_draft_ids": [],
                "created_at": now,
                "updated_at": now,
            }
        },
        upsert=True,
        return_document=ReturnDocument.AFTER,
    )
    assert doc is not None
    return doc


def append_messages(
    session_id: str,
    new_messages: list[dict[str, Any]],
    max_history: int = 24,
    db: Database | None = None,
) -> None:
    now = utc_now()
    _col(db).update_one(
        {"session_id": session_id.strip()},
        {
            "$push": {"messages": {"$each": new_messages, "$slice": -max_history}},
            "$set": {"updated_at": now},
        },
    )


def save_active_draft(
    session_id: str,
    draft: dict[str, Any],
    db: Database | None = None,
) -> None:
    _col(db).update_one(
        {"session_id": session_id.strip()},
        {"$set": {"active_draft": draft, "updated_at": utc_now()}},
    )


def discard_active_draft(
    session_id: str,
    user_id: str,
    db: Database | None = None,
) -> dict[str, Any]:
    user_oid = to_object_id(user_id, "user_id")
    updated = _col(db).find_one_and_update(
        {"session_id": session_id.strip(), "user_id": user_oid},
        {"$set": {"active_draft": None, "updated_at": utc_now()}},
        return_document=ReturnDocument.AFTER,
    )
    if updated is None:
        raise NotFoundError(f"Agent session '{session_id}' not found.")
    return updated


def acquire_draft_confirmation_lock(
    session_id: str,
    user_id: str,
    draft_id: str,
    db: Database | None = None,
) -> dict[str, Any]:
    """Atomically transition a draft from `awaiting_confirmation` -> `confirming`.

    Prevents duplicate order creation under double-clicks or concurrent requests.
    """
    user_oid = to_object_id(user_id, "user_id")
    locked = _col(db).find_one_and_update(
        {
            "session_id": session_id.strip(),
            "user_id": user_oid,
            "active_draft.draft_id": draft_id,
            "active_draft.status": "awaiting_confirmation",
        },
        {"$set": {"active_draft.status": "confirming", "updated_at": utc_now()}},
        return_document=ReturnDocument.AFTER,
    )
    if locked is None:
        existing = _col(db).find_one({"session_id": session_id.strip(), "user_id": user_oid})
        if existing is None:
            raise NotFoundError(f"Agent session '{session_id}' not found.")
        confirmed_ids = existing.get("confirmed_draft_ids") or []
        if draft_id in confirmed_ids:
            raise ConflictError("This order draft has already been confirmed.")
        active = existing.get("active_draft")
        if active is None or active.get("draft_id") != draft_id:
            raise NotFoundError("No matching pending order draft found.")
        raise ConflictError("This order draft is already being processed.")
    return locked


def mark_draft_confirmed(
    session_id: str,
    draft_id: str,
    order_number: str,
    db: Database | None = None,
) -> None:
    _col(db).update_one(
        {"session_id": session_id.strip()},
        {
            "$set": {
                "active_draft.status": "confirmed",
                "active_draft.confirmed_order_number": order_number,
                "updated_at": utc_now(),
            },
            "$addToSet": {"confirmed_draft_ids": draft_id},
        },
    )


def release_draft_confirmation_lock(
    session_id: str,
    draft_id: str,
    db: Database | None = None,
) -> None:
    """Restore draft to `awaiting_confirmation` if order creation fails."""
    _col(db).update_one(
        {
            "session_id": session_id.strip(),
            "active_draft.draft_id": draft_id,
            "active_draft.status": "confirming",
        },
        {"$set": {"active_draft.status": "awaiting_confirmation", "updated_at": utc_now()}},
    )
