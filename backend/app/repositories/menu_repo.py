"""PyMongo repository for the `menu_items` collection.

All menu prices and availability statuses are always retrieved live from MongoDB.
"""

from typing import Any

from bson import ObjectId
from pymongo import ASCENDING, ReturnDocument
from pymongo.collection import Collection
from pymongo.database import Database
from pymongo.errors import DuplicateKeyError

from app.core.database import get_database
from app.utils.constants import CollectionName, DEFAULT_CURRENCY
from app.utils.exceptions import ConflictError, NotFoundError
from app.utils.helpers import slugify, to_object_id, utc_now


def _col(db: Database | None = None) -> Collection[dict[str, Any]]:
    return (db if db is not None else get_database())[CollectionName.MENU_ITEMS.value]


def create_menu_item(
    *,
    name: str,
    description: str,
    category_id: str | ObjectId,
    price: float,
    image_url: str,
    image_id: str | ObjectId | None = None,
    ar_enabled: bool = False,
    model_3d_url: str | None = None,
    model_3d_id: str | ObjectId | None = None,
    sale_percent: float = 0.0,
    has_spice_level: bool = False,
    addon_groups: list[dict[str, Any]] | None = None,
    is_available: bool = True,
    currency: str = DEFAULT_CURRENCY,
    tags: list[str] | None = None,
    prep_time_minutes: int = 15,
    db: Database | None = None,
) -> dict[str, Any]:
    now = utc_now()
    doc: dict[str, Any] = {
        "name": name.strip(),
        "slug": slugify(name),
        "description": description.strip(),
        "category_id": to_object_id(category_id, "category_id"),
        "price": float(price),
        "currency": currency,
        "is_available": bool(is_available),
        "image_url": image_url.strip(),
        "image_id": to_object_id(image_id, "image_id") if image_id else None,
        "ar_enabled": bool(ar_enabled),
        "model_3d_url": model_3d_url.strip() if model_3d_url and model_3d_url.strip() else None,
        "model_3d_id": to_object_id(model_3d_id, "model_3d_id") if model_3d_id else None,
        "sale_percent": round(max(0.0, min(90.0, float(sale_percent))), 2),
        "has_spice_level": bool(has_spice_level),
        "addon_groups": addon_groups or [],
        "tags": [t.strip().lower() for t in (tags or []) if t.strip()],
        "prep_time_minutes": int(prep_time_minutes),
        "created_at": now,
        "updated_at": now,
    }
    try:
        result = _col(db).insert_one(doc)
    except DuplicateKeyError as exc:
        raise ConflictError(f"Menu item '{doc['name']}' already exists.") from exc
    doc["_id"] = result.inserted_id
    return doc


def get_menu_item_by_id(menu_item_id: str | ObjectId, db: Database | None = None) -> dict[str, Any] | None:
    return _col(db).find_one({"_id": to_object_id(menu_item_id, "menu_item_id")})


def get_menu_item_by_slug(slug: str, db: Database | None = None) -> dict[str, Any] | None:
    return _col(db).find_one({"slug": slug.strip().lower()})


def get_menu_with_inventory(
    *,
    category_id: str | ObjectId | None = None,
    search: str | None = None,
    available_only: bool = False,
    max_price: float | None = None,
    db: Database | None = None,
) -> list[dict[str, Any]]:
    """Fetch menu items joined with live category name and MongoDB stock quantity."""
    match_stage: dict[str, Any] = {}
    if category_id is not None:
        match_stage["category_id"] = to_object_id(category_id, "category_id")
    if available_only:
        match_stage["is_available"] = True
    if max_price is not None:
        match_stage["price"] = {"$lte": float(max_price)}
    if search and search.strip():
        match_stage["$text"] = {"$search": search.strip()}

    pipeline: list[dict[str, Any]] = []
    if match_stage:
        pipeline.append({"$match": match_stage})

    pipeline.extend(
        [
            {
                "$lookup": {
                    "from": CollectionName.CATEGORIES.value,
                    "localField": "category_id",
                    "foreignField": "_id",
                    "as": "category_doc",
                }
            },
            {
                "$lookup": {
                    "from": CollectionName.INVENTORY.value,
                    "localField": "_id",
                    "foreignField": "menu_item_id",
                    "as": "inventory_doc",
                }
            },
            {
                "$addFields": {
                    "category_name": {"$ifNull": [{"$arrayElemAt": ["$category_doc.name", 0]}, None]},
                    "stock_quantity": {"$ifNull": [{"$arrayElemAt": ["$inventory_doc.stock_quantity", 0]}, 0]},
                    "low_stock_threshold": {
                        "$ifNull": [{"$arrayElemAt": ["$inventory_doc.low_stock_threshold", 0]}, 0]
                    },
                }
            },
            {"$project": {"category_doc": 0, "inventory_doc": 0}},
            {"$sort": {"name": ASCENDING}},
        ]
    )
    return list(_col(db).aggregate(pipeline))


def get_live_price_and_stock(menu_item_id: str | ObjectId, db: Database | None = None) -> dict[str, Any] | None:
    """Return authoritative price, availability, and stock directly from MongoDB."""
    oid = to_object_id(menu_item_id, "menu_item_id")
    pipeline: list[dict[str, Any]] = [
        {"$match": {"_id": oid}},
        {
            "$lookup": {
                "from": CollectionName.INVENTORY.value,
                "localField": "_id",
                "foreignField": "menu_item_id",
                "as": "inventory_doc",
            }
        },
        {
            "$project": {
                "name": 1,
                "price": 1,
                "sale_percent": 1,
                "currency": 1,
                "is_available": 1,
                "category_id": 1,
                "stock_quantity": {"$ifNull": [{"$arrayElemAt": ["$inventory_doc.stock_quantity", 0]}, 0]},
                "low_stock_threshold": {
                    "$ifNull": [{"$arrayElemAt": ["$inventory_doc.low_stock_threshold", 0]}, 0]
                },
            }
        },
    ]
    rows = list(_col(db).aggregate(pipeline))
    return rows[0] if rows else None


def get_menu_item_with_inventory_by_id(
    menu_item_id: str | ObjectId,
    db: Database | None = None,
) -> dict[str, Any] | None:
    """Return a single menu item enriched with category name and live stock."""
    oid = to_object_id(menu_item_id, "menu_item_id")
    pipeline: list[dict[str, Any]] = [
        {"$match": {"_id": oid}},
        {
            "$lookup": {
                "from": CollectionName.CATEGORIES.value,
                "localField": "category_id",
                "foreignField": "_id",
                "as": "category_doc",
            }
        },
        {
            "$lookup": {
                "from": CollectionName.INVENTORY.value,
                "localField": "_id",
                "foreignField": "menu_item_id",
                "as": "inventory_doc",
            }
        },
        {
            "$addFields": {
                "category_name": {"$ifNull": [{"$arrayElemAt": ["$category_doc.name", 0]}, None]},
                "stock_quantity": {"$ifNull": [{"$arrayElemAt": ["$inventory_doc.stock_quantity", 0]}, 0]},
                "low_stock_threshold": {
                    "$ifNull": [{"$arrayElemAt": ["$inventory_doc.low_stock_threshold", 0]}, 0]
                },
            }
        },
        {"$project": {"category_doc": 0, "inventory_doc": 0}},
    ]
    rows = list(_col(db).aggregate(pipeline))
    return rows[0] if rows else None


def update_menu_item(
    menu_item_id: str | ObjectId,
    updates: dict[str, Any],
    db: Database | None = None,
) -> dict[str, Any]:
    """Update fields on an existing menu item."""
    oid = to_object_id(menu_item_id, "menu_item_id")
    clean_updates: dict[str, Any] = {}
    for key, value in updates.items():
        if value is None:
            continue
        if key == "name":
            clean_updates["name"] = value.strip()
            clean_updates["slug"] = slugify(value)
        elif key == "description":
            clean_updates["description"] = value.strip()
        elif key == "category_id":
            clean_updates["category_id"] = to_object_id(value, "category_id")
        elif key == "price":
            clean_updates["price"] = float(value)
        elif key == "image_url":
            clean_updates["image_url"] = value.strip()
        elif key == "image_id":
            clean_updates["image_id"] = to_object_id(value, "image_id") if value else None
        elif key == "ar_enabled":
            clean_updates["ar_enabled"] = bool(value)
        elif key == "model_3d_url":
            clean_updates["model_3d_url"] = value.strip() if value and value.strip() else None
        elif key == "model_3d_id":
            clean_updates["model_3d_id"] = to_object_id(value, "model_3d_id") if value else None
        elif key == "tags":
            clean_updates["tags"] = [t.strip().lower() for t in value if t.strip()]
        elif key == "prep_time_minutes":
            clean_updates["prep_time_minutes"] = int(value)
        elif key == "is_available":
            clean_updates["is_available"] = bool(value)
        elif key == "sale_percent":
            clean_updates["sale_percent"] = round(max(0.0, min(90.0, float(value))), 2)
        elif key == "has_spice_level":
            clean_updates["has_spice_level"] = bool(value)
        elif key == "addon_groups":
            clean_groups: list[dict[str, Any]] = []
            for grp in value:
                gname = str(grp.get("name", "")).strip()
                if not gname:
                    continue
                sel_type = "single" if grp.get("selection_type") == "single" else "multi"
                clean_opts: list[dict[str, Any]] = []
                for opt in grp.get("options") or []:
                    oname = str(opt.get("name", "")).strip()
                    if not oname:
                        continue
                    clean_opts.append(
                        {
                            "name": oname,
                            "extra_price": round(max(0.0, float(opt.get("extra_price", 0.0))), 2),
                        }
                    )
                clean_groups.append(
                    {"name": gname, "selection_type": sel_type, "options": clean_opts}
                )
            clean_updates["addon_groups"] = clean_groups

    clean_updates["updated_at"] = utc_now()
    try:
        updated = _col(db).find_one_and_update(
            {"_id": oid},
            {"$set": clean_updates},
            return_document=ReturnDocument.AFTER,
        )
    except DuplicateKeyError as exc:
        raise ConflictError("Another menu item with this name already exists.") from exc

    if updated is None:
        raise NotFoundError(f"Menu item '{menu_item_id}' not found.")
    return updated


def delete_menu_item(menu_item_id: str | ObjectId, db: Database | None = None) -> dict[str, Any]:
    """Delete a menu item document and return the deleted record."""
    oid = to_object_id(menu_item_id, "menu_item_id")
    deleted = _col(db).find_one_and_delete({"_id": oid})
    if deleted is None:
        raise NotFoundError(f"Menu item '{menu_item_id}' not found.")
    return deleted


def bulk_update_sale(
    menu_item_ids: list[str],
    sale_percent: float,
    db: Database | None = None,
) -> int:
    """Apply or clear a percentage sale across multiple menu items at once."""
    oids = [to_object_id(mid, "menu_item_id") for mid in menu_item_ids]
    pct = round(max(0.0, min(90.0, float(sale_percent))), 2)
    res = _col(db).update_many(
        {"_id": {"$in": oids}},
        {"$set": {"sale_percent": pct, "updated_at": utc_now()}},
    )
    return int(res.modified_count)
