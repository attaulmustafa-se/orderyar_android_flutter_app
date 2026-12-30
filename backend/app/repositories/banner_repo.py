"""MongoDB data access for the `hero_banners` collection."""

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
    return target[CollectionName.HERO_BANNERS.value]


def list_banners(*, active_only: bool = True, db: Database | None = None) -> list[dict[str, Any]]:
    query: dict[str, Any] = {"is_active": True} if active_only else {}
    return list(
        _col(db).find(query).sort([("display_order", ASCENDING), ("created_at", DESCENDING)])
    )


def get_banner_by_id(banner_id: str | ObjectId, db: Database | None = None) -> dict[str, Any] | None:
    oid = to_object_id(banner_id, "banner_id")
    return _col(db).find_one({"_id": oid})


def create_banner(data: dict[str, Any], db: Database | None = None) -> dict[str, Any]:
    now = utc_now()
    doc: dict[str, Any] = {
        "title": data.get("title"),
        "subtitle": data.get("subtitle"),
        "badge_text": data.get("badge_text"),
        "cta_label": data.get("cta_label"),
        "image_url": str(data["image_url"]).strip(),
        "image_id": to_object_id(data["image_id"], "image_id") if data.get("image_id") else None,
        "target_route": data.get("target_route") or "/menu",
        "target_menu_item_id": data.get("target_menu_item_id"),
        "display_order": int(data.get("display_order", 0)),
        "hide_text_overlay": bool(data.get("hide_text_overlay", False)),
        "is_active": bool(data.get("is_active", True)),
        "created_at": now,
        "updated_at": now,
    }
    res = _col(db).insert_one(doc)
    doc["_id"] = res.inserted_id
    return doc


def update_banner(
    banner_id: str | ObjectId,
    updates: dict[str, Any],
    db: Database | None = None,
) -> dict[str, Any]:
    oid = to_object_id(banner_id, "banner_id")
    clean: dict[str, Any] = {}
    for key in (
        "title",
        "subtitle",
        "badge_text",
        "cta_label",
        "image_url",
        "target_route",
        "target_menu_item_id",
    ):
        if key in updates:
            val = updates[key]
            clean[key] = val.strip() if isinstance(val, str) and val.strip() else None
    if "image_id" in updates:
        clean["image_id"] = to_object_id(updates["image_id"], "image_id") if updates["image_id"] else None
    if "display_order" in updates and updates["display_order"] is not None:
        clean["display_order"] = int(updates["display_order"])
    if "hide_text_overlay" in updates and updates["hide_text_overlay"] is not None:
        clean["hide_text_overlay"] = bool(updates["hide_text_overlay"])
    if "is_active" in updates and updates["is_active"] is not None:
        clean["is_active"] = bool(updates["is_active"])
    clean["updated_at"] = utc_now()

    updated = _col(db).find_one_and_update(
        {"_id": oid},
        {"$set": clean},
        return_document=ReturnDocument.AFTER,
    )
    if updated is None:
        raise NotFoundError(f"Hero banner '{banner_id}' not found.")
    return updated


def delete_banner(banner_id: str | ObjectId, db: Database | None = None) -> dict[str, Any]:
    oid = to_object_id(banner_id, "banner_id")
    deleted = _col(db).find_one_and_delete({"_id": oid})
    if deleted is None:
        raise NotFoundError(f"Hero banner '{banner_id}' not found.")
    return deleted
