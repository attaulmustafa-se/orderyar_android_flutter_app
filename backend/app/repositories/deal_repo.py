"""MongoDB data access for the `deals` collection."""

from __future__ import annotations

from typing import Any

from bson import ObjectId
from pymongo import ASCENDING, DESCENDING, ReturnDocument
from pymongo.database import Database

from app.core.database import get_database
from app.utils.helpers import to_object_id, utc_now
from app.utils.constants import CollectionName
from app.utils.exceptions import NotFoundError


def _col(db: Database | None = None):
    target = db if db is not None else get_database()
    return target[CollectionName.DEALS.value]


def list_deals(*, active_only: bool = True, db: Database | None = None) -> list[dict[str, Any]]:
    query: dict[str, Any] = {"is_active": True} if active_only else {}
    return list(_col(db).find(query).sort([("display_order", ASCENDING), ("created_at", DESCENDING)]))


def create_deal(data: dict[str, Any], db: Database | None = None) -> dict[str, Any]:
    now = utc_now()
    doc: dict[str, Any] = {
        "title": data["title"].strip(),
        "description": (data.get("description") or "").strip(),
        "image_url": data.get("image_url"),
        "items": list(data["items"]),
        "original_price": round(float(data.get("original_price", 0.0)), 2),
        "deal_price": round(float(data["deal_price"]), 2),
        "is_active": bool(data.get("is_active", True)),
        "display_order": int(data.get("display_order", 0)),
        "created_at": now,
        "updated_at": now,
    }
    res = _col(db).insert_one(doc)
    doc["_id"] = res.inserted_id
    return doc


def update_deal(
    deal_id: str | ObjectId,
    updates: dict[str, Any],
    db: Database | None = None,
) -> dict[str, Any]:
    oid = to_object_id(deal_id, "deal_id")
    clean = dict(updates)
    clean["updated_at"] = utc_now()
    updated = _col(db).find_one_and_update(
        {"_id": oid},
        {"$set": clean},
        return_document=ReturnDocument.AFTER,
    )
    if updated is None:
        raise NotFoundError(f"Deal '{deal_id}' not found.")
    return updated


def delete_deal(deal_id: str | ObjectId, db: Database | None = None) -> dict[str, Any]:
    oid = to_object_id(deal_id, "deal_id")
    deleted = _col(db).find_one_and_delete({"_id": oid})
    if deleted is None:
        raise NotFoundError(f"Deal '{deal_id}' not found.")
    return deleted
