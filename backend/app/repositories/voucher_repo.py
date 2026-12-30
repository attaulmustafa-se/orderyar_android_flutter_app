"""PyMongo repository for `vouchers` and `voucher_redemptions`."""

from datetime import datetime
from typing import Any

from bson import ObjectId
from pymongo import DESCENDING, ReturnDocument
from pymongo.collection import Collection
from pymongo.database import Database
from pymongo.errors import DuplicateKeyError

from app.core.database import get_database
from app.utils.constants import CollectionName, VoucherType
from app.utils.exceptions import ConflictError, NotFoundError
from app.utils.helpers import to_object_id, utc_now


def _vouchers(db: Database | None = None) -> Collection[dict[str, Any]]:
    return (db if db is not None else get_database())[CollectionName.VOUCHERS.value]


def _redemptions(db: Database | None = None) -> Collection[dict[str, Any]]:
    return (db if db is not None else get_database())[CollectionName.VOUCHER_REDEMPTIONS.value]


def create_voucher(
    *,
    code: str,
    description: str,
    discount_type: VoucherType,
    discount_value: float,
    min_order_amount: float = 0.0,
    max_discount: float | None = None,
    start_date: datetime | None = None,
    expiry_date: datetime | None = None,
    total_usage_limit: int | None = None,
    per_customer_limit: int = 1,
    is_active: bool = True,
    db: Database | None = None,
) -> dict[str, Any]:
    now = utc_now()
    doc: dict[str, Any] = {
        "code": code.strip().upper(),
        "description": description.strip(),
        "discount_type": discount_type.value if isinstance(discount_type, VoucherType) else discount_type,
        "discount_value": round(float(discount_value), 2),
        "min_order_amount": round(float(min_order_amount), 2),
        "max_discount": round(float(max_discount), 2) if max_discount is not None else None,
        "start_date": start_date,
        "expiry_date": expiry_date,
        "total_usage_limit": int(total_usage_limit) if total_usage_limit is not None else None,
        "per_customer_limit": int(per_customer_limit),
        "used_count": 0,
        "is_active": bool(is_active),
        "created_at": now,
        "updated_at": now,
    }
    try:
        res = _vouchers(db).insert_one(doc)
    except DuplicateKeyError as exc:
        raise ConflictError(f"Voucher code '{doc['code']}' already exists.") from exc
    doc["_id"] = res.inserted_id
    return doc


def get_by_id(voucher_id: str | ObjectId, db: Database | None = None) -> dict[str, Any] | None:
    return _vouchers(db).find_one({"_id": to_object_id(voucher_id, "voucher_id")})


def get_by_code(code: str, db: Database | None = None) -> dict[str, Any] | None:
    return _vouchers(db).find_one({"code": code.strip().upper()})


def list_vouchers(active_only: bool = False, db: Database | None = None) -> list[dict[str, Any]]:
    query: dict[str, Any] = {"is_active": True} if active_only else {}
    return list(_vouchers(db).find(query).sort("created_at", DESCENDING))


def update_voucher(
    voucher_id: str | ObjectId,
    updates: dict[str, Any],
    db: Database | None = None,
) -> dict[str, Any]:
    clean = dict(updates)
    clean["updated_at"] = utc_now()
    if "discount_type" in clean and isinstance(clean["discount_type"], VoucherType):
        clean["discount_type"] = clean["discount_type"].value
    updated = _vouchers(db).find_one_and_update(
        {"_id": to_object_id(voucher_id, "voucher_id")},
        {"$set": clean},
        return_document=ReturnDocument.AFTER,
    )
    if updated is None:
        raise NotFoundError(f"Voucher '{voucher_id}' not found.")
    return updated


def delete_voucher(voucher_id: str | ObjectId, db: Database | None = None) -> dict[str, Any]:
    deleted = _vouchers(db).find_one_and_delete({"_id": to_object_id(voucher_id, "voucher_id")})
    if deleted is None:
        raise NotFoundError(f"Voucher '{voucher_id}' not found.")
    return deleted


def count_customer_redemptions(
    voucher_id: ObjectId,
    customer_id: ObjectId,
    db: Database | None = None,
) -> int:
    return _redemptions(db).count_documents({"voucher_id": voucher_id, "customer_id": customer_id})


def reserve_voucher_usage_atomic(
    voucher_id: ObjectId,
    db: Database | None = None,
) -> dict[str, Any] | None:
    """Atomically increment used_count only if still active and below total_usage_limit."""
    query: dict[str, Any] = {
        "_id": voucher_id,
        "is_active": True,
        "$or": [
            {"total_usage_limit": None},
            {"$expr": {"$lt": ["$used_count", "$total_usage_limit"]}},
        ],
    }
    return _vouchers(db).find_one_and_update(
        query,
        {"$inc": {"used_count": 1}, "$set": {"updated_at": utc_now()}},
        return_document=ReturnDocument.AFTER,
    )


def release_voucher_usage_atomic(voucher_id: ObjectId, db: Database | None = None) -> None:
    """Roll back a reserved voucher increment if order creation fails."""
    _vouchers(db).find_one_and_update(
        {"_id": voucher_id, "used_count": {"$gt": 0}},
        {"$inc": {"used_count": -1}, "$set": {"updated_at": utc_now()}},
    )


def record_redemption(
    *,
    voucher_id: ObjectId,
    voucher_code: str,
    customer_id: ObjectId,
    order_id: ObjectId | None,
    order_number: str | None,
    discount_amount: float,
    db: Database | None = None,
) -> dict[str, Any]:
    doc = {
        "voucher_id": voucher_id,
        "voucher_code": voucher_code,
        "customer_id": customer_id,
        "order_id": order_id,
        "order_number": order_number,
        "discount_amount": round(float(discount_amount), 2),
        "created_at": utc_now(),
    }
    res = _redemptions(db).insert_one(doc)
    doc["_id"] = res.inserted_id
    return doc


def delete_redemption(redemption_id: ObjectId, db: Database | None = None) -> None:
    _redemptions(db).delete_one({"_id": redemption_id})
