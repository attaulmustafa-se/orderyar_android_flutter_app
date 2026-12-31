"""PyMongo repository for the `categories` collection."""

from typing import Any

from pymongo import ASCENDING, ReturnDocument
from pymongo.collection import Collection
from pymongo.database import Database
from pymongo.errors import DuplicateKeyError

from app.core.database import get_database
from app.utils.constants import CollectionName
from app.utils.exceptions import ConflictError, NotFoundError
from app.utils.helpers import slugify, to_object_id, utc_now


def _col(db: Database | None = None) -> Collection[dict[str, Any]]:
    return (db if db is not None else get_database())[CollectionName.CATEGORIES.value]


def create_category(
    *,
    name: str,
    description: str | None = None,
    image_url: str | None = None,
    display_order: int = 0,
    is_active: bool = True,
    db: Database | None = None,
) -> dict[str, Any]:
    now = utc_now()
    doc: dict[str, Any] = {
        "name": name.strip(),
        "slug": slugify(name),
        "description": description.strip() if description else None,
        "image_url": image_url.strip() if image_url and image_url.strip() else None,
        "display_order": int(display_order),
        "is_active": is_active,
        "created_at": now,
        "updated_at": now,
    }
    try:
        result = _col(db).insert_one(doc)
    except DuplicateKeyError as exc:
        raise ConflictError(f"Category '{doc['name']}' already exists.") from exc
    doc["_id"] = result.inserted_id
    return doc


def get_category_by_id(category_id: str, db: Database | None = None) -> dict[str, Any] | None:
    return _col(db).find_one({"_id": to_object_id(category_id, "category_id")})


def get_category_by_slug(slug: str, db: Database | None = None) -> dict[str, Any] | None:
    return _col(db).find_one({"slug": slug.strip().lower()})


def list_categories(active_only: bool = False, db: Database | None = None) -> list[dict[str, Any]]:
    query: dict[str, Any] = {"is_active": True} if active_only else {}
    return list(_col(db).find(query).sort("display_order", ASCENDING))


def update_category(
    category_id: str,
    updates: dict[str, Any],
    db: Database | None = None,
) -> dict[str, Any]:
    oid = to_object_id(category_id, "category_id")
    clean: dict[str, Any] = {}
    for key, value in updates.items():
        if value is None:
            continue
        if key == "name":
            clean["name"] = value.strip()
            clean["slug"] = slugify(value)
        elif key == "description":
            clean["description"] = value.strip() if value else None
        elif key == "image_url":
            clean["image_url"] = value.strip() if value and value.strip() else None
        elif key == "display_order":
            clean["display_order"] = int(value)
        elif key == "is_active":
            clean["is_active"] = bool(value)

    clean["updated_at"] = utc_now()
    try:
        updated = _col(db).find_one_and_update(
            {"_id": oid},
            {"$set": clean},
            return_document=ReturnDocument.AFTER,
        )
    except DuplicateKeyError as exc:
        raise ConflictError("Another category with this name already exists.") from exc
    if updated is None:
        raise NotFoundError(f"Category '{category_id}' not found.")
    return updated


def delete_category(category_id: str, db: Database | None = None) -> dict[str, Any]:
    oid = to_object_id(category_id, "category_id")
    target_db = db if db is not None else get_database()
    linked_count = target_db[CollectionName.MENU_ITEMS.value].count_documents({"category_id": oid})
    if linked_count > 0:
        raise ConflictError(
            f"Cannot delete category while {linked_count} menu item(s) still belong to it."
        )
    deleted = _col(db).find_one_and_delete({"_id": oid})
    if deleted is None:
        raise NotFoundError(f"Category '{category_id}' not found.")
    return deleted
