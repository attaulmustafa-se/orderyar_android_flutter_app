"""PyMongo repository for the `inventory` collection.

Prevents negative stock quantities both at the application query layer
(atomic conditional `$gte` updates) and at the MongoDB `$jsonSchema` validator level.
"""

from typing import Any

from bson import ObjectId
from pymongo import ReturnDocument
from pymongo.collection import Collection
from pymongo.database import Database
from pymongo.errors import DuplicateKeyError

from app.core.database import get_database
from app.utils.constants import CollectionName
from app.utils.exceptions import ConflictError, InsufficientStockError, NotFoundError, ValidationError
from app.utils.helpers import to_object_id, utc_now


def _col(db: Database | None = None) -> Collection[dict[str, Any]]:
    return (db if db is not None else get_database())[CollectionName.INVENTORY.value]


def create_inventory_record(
    *,
    menu_item_id: str | ObjectId,
    stock_quantity: int,
    low_stock_threshold: int = 5,
    unit: str = "serving",
    db: Database | None = None,
) -> dict[str, Any]:
    if stock_quantity < 0:
        raise ValidationError("Stock quantity cannot be negative.")
    if low_stock_threshold < 0:
        raise ValidationError("Low stock threshold cannot be negative.")

    now = utc_now()
    doc: dict[str, Any] = {
        "menu_item_id": to_object_id(menu_item_id, "menu_item_id"),
        "stock_quantity": int(stock_quantity),
        "low_stock_threshold": int(low_stock_threshold),
        "unit": unit.strip(),
        "last_restocked_at": now if stock_quantity > 0 else None,
        "created_at": now,
        "updated_at": now,
    }
    try:
        result = _col(db).insert_one(doc)
    except DuplicateKeyError as exc:
        raise ConflictError(f"Inventory already exists for menu_item_id '{menu_item_id}'.") from exc
    doc["_id"] = result.inserted_id
    return doc


def get_inventory_by_menu_item(
    menu_item_id: str | ObjectId,
    db: Database | None = None,
) -> dict[str, Any] | None:
    return _col(db).find_one({"menu_item_id": to_object_id(menu_item_id, "menu_item_id")})


def set_stock_quantity(
    menu_item_id: str | ObjectId,
    stock_quantity: int,
    db: Database | None = None,
) -> dict[str, Any]:
    if stock_quantity < 0:
        raise ValidationError("Stock quantity cannot be negative.")

    oid = to_object_id(menu_item_id, "menu_item_id")
    now = utc_now()
    update_fields: dict[str, Any] = {"stock_quantity": int(stock_quantity), "updated_at": now}
    if stock_quantity > 0:
        update_fields["last_restocked_at"] = now

    updated = _col(db).find_one_and_update(
        {"menu_item_id": oid},
        {"$set": update_fields},
        return_document=ReturnDocument.AFTER,
    )
    if updated is None:
        raise NotFoundError(f"Inventory record not found for menu_item_id '{menu_item_id}'.")
    return updated


def decrement_stock_atomic(
    menu_item_id: str | ObjectId,
    quantity: int,
    db: Database | None = None,
) -> dict[str, Any]:
    """Atomically decrement stock only if sufficient quantity is available.

    Guarantees stock never drops below zero even under concurrent requests.
    """
    if quantity <= 0:
        raise ValidationError("Decrement quantity must be a positive integer.")

    oid = to_object_id(menu_item_id, "menu_item_id")
    now = utc_now()
    updated = _col(db).find_one_and_update(
        {"menu_item_id": oid, "stock_quantity": {"$gte": int(quantity)}},
        {"$inc": {"stock_quantity": -int(quantity)}, "$set": {"updated_at": now}},
        return_document=ReturnDocument.AFTER,
    )
    if updated is None:
        existing = _col(db).find_one({"menu_item_id": oid})
        if existing is None:
            raise NotFoundError(f"Inventory record not found for menu_item_id '{menu_item_id}'.")
        available = int(existing.get("stock_quantity", 0))
        raise InsufficientStockError(
            f"Insufficient stock for item {menu_item_id}: requested {quantity}, available {available}.",
            menu_item_id=str(oid),
            requested=quantity,
            available=available,
        )
    return updated


def increment_stock_atomic(
    menu_item_id: str | ObjectId,
    quantity: int,
    db: Database | None = None,
) -> dict[str, Any]:
    """Atomically restore or restock inventory quantity."""
    if quantity <= 0:
        raise ValidationError("Increment quantity must be a positive integer.")

    oid = to_object_id(menu_item_id, "menu_item_id")
    now = utc_now()
    updated = _col(db).find_one_and_update(
        {"menu_item_id": oid},
        {
            "$inc": {"stock_quantity": int(quantity)},
            "$set": {"updated_at": now, "last_restocked_at": now},
        },
        return_document=ReturnDocument.AFTER,
    )
    if updated is None:
        raise NotFoundError(f"Inventory record not found for menu_item_id '{menu_item_id}'.")
    return updated


def list_low_stock_items(db: Database | None = None) -> list[dict[str, Any]]:
    """Return inventory records where stock_quantity <= low_stock_threshold."""
    pipeline: list[dict[str, Any]] = [
        {"$match": {"$expr": {"$lte": ["$stock_quantity", "$low_stock_threshold"]}}},
        {
            "$lookup": {
                "from": CollectionName.MENU_ITEMS.value,
                "localField": "menu_item_id",
                "foreignField": "_id",
                "as": "menu_item",
            }
        },
        {
            "$addFields": {
                "menu_item_name": {"$arrayElemAt": ["$menu_item.name", 0]},
                "price": {"$arrayElemAt": ["$menu_item.price", 0]},
            }
        },
        {"$project": {"menu_item": 0}},
        {"$sort": {"stock_quantity": 1}},
    ]
    return list(_col(db).aggregate(pipeline))


def list_all_inventory_with_menu(
    low_stock_only: bool = False,
    db: Database | None = None,
) -> list[dict[str, Any]]:
    """Return all inventory records joined with menu item metadata."""
    pipeline: list[dict[str, Any]] = []
    if low_stock_only:
        pipeline.append({"$match": {"$expr": {"$lte": ["$stock_quantity", "$low_stock_threshold"]}}})

    pipeline.extend(
        [
            {
                "$lookup": {
                    "from": CollectionName.MENU_ITEMS.value,
                    "localField": "menu_item_id",
                    "foreignField": "_id",
                    "as": "menu_item",
                }
            },
            {
                "$addFields": {
                    "menu_item_name": {"$arrayElemAt": ["$menu_item.name", 0]},
                    "menu_item_price": {"$arrayElemAt": ["$menu_item.price", 0]},
                    "menu_item_is_available": {"$arrayElemAt": ["$menu_item.is_available", 0]},
                }
            },
            {"$project": {"menu_item": 0}},
            {"$sort": {"stock_quantity": 1}},
        ]
    )
    return list(_col(db).aggregate(pipeline))


def update_inventory_record(
    menu_item_id: str | ObjectId,
    *,
    stock_quantity: int,
    low_stock_threshold: int | None = None,
    unit: str | None = None,
    db: Database | None = None,
) -> dict[str, Any]:
    """Update stock count and optional metadata while rejecting negative values."""
    if stock_quantity < 0:
        raise ValidationError("Stock quantity cannot be negative.")
    if low_stock_threshold is not None and low_stock_threshold < 0:
        raise ValidationError("Low stock threshold cannot be negative.")

    oid = to_object_id(menu_item_id, "menu_item_id")
    now = utc_now()
    update_fields: dict[str, Any] = {"stock_quantity": int(stock_quantity), "updated_at": now}
    if stock_quantity > 0:
        update_fields["last_restocked_at"] = now
    if low_stock_threshold is not None:
        update_fields["low_stock_threshold"] = int(low_stock_threshold)
    if unit is not None:
        update_fields["unit"] = unit.strip()

    updated = _col(db).find_one_and_update(
        {"menu_item_id": oid},
        {"$set": update_fields},
        return_document=ReturnDocument.AFTER,
    )
    if updated is None:
        raise NotFoundError(f"Inventory record not found for menu_item_id '{menu_item_id}'.")
    return updated


def delete_inventory_by_menu_item(
    menu_item_id: str | ObjectId,
    db: Database | None = None,
) -> None:
    """Remove the inventory document linked to a deleted menu item."""
    _col(db).delete_one({"menu_item_id": to_object_id(menu_item_id, "menu_item_id")})
