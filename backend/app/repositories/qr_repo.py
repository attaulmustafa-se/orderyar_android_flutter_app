"""PyMongo repository for secure opaque `qr_codes`."""

from datetime import datetime
from typing import Any

from bson import ObjectId
from pymongo import DESCENDING, ReturnDocument
from pymongo.collection import Collection
from pymongo.database import Database

from app.core.database import get_database
from app.utils.constants import CollectionName
from app.utils.exceptions import NotFoundError
from app.utils.helpers import to_object_id, utc_now


def _col(db: Database | None = None) -> Collection[dict[str, Any]]:
    return (db if db is not None else get_database())[CollectionName.QR_CODES.value]


def create_qr(
    *,
    token: str,
    qr_type: str,
    restaurant_key: str,
    restaurant_name: str,
    table_number: str | None,
    label: str,
    expires_at: datetime | None = None,
    db: Database | None = None,
) -> dict[str, Any]:
    now = utc_now()
    doc: dict[str, Any] = {
        "token": token,
        "qr_type": qr_type,
        "restaurant_key": restaurant_key,
        "restaurant_name": restaurant_name,
        "table_number": table_number.strip() if table_number else None,
        "label": label.strip(),
        "is_active": True,
        "scan_count": 0,
        "expires_at": expires_at,
        "created_at": now,
        "updated_at": now,
    }
    res = _col(db).insert_one(doc)
    doc["_id"] = res.inserted_id
    return doc


def get_by_id(qr_id: str | ObjectId, db: Database | None = None) -> dict[str, Any] | None:
    return _col(db).find_one({"_id": to_object_id(qr_id, "qr_id")})


def get_by_token(token: str, db: Database | None = None) -> dict[str, Any] | None:
    return _col(db).find_one({"token": token.strip()})


def list_qr_codes(db: Database | None = None) -> list[dict[str, Any]]:
    return list(_col(db).find({}).sort("created_at", DESCENDING))


def deactivate_qr(qr_id: str | ObjectId, db: Database | None = None) -> dict[str, Any]:
    updated = _col(db).find_one_and_update(
        {"_id": to_object_id(qr_id, "qr_id")},
        {"$set": {"is_active": False, "updated_at": utc_now()}},
        return_document=ReturnDocument.AFTER,
    )
    if updated is None:
        raise NotFoundError(f"QR code '{qr_id}' not found.")
    return updated


def increment_scan_count(qr_id: ObjectId, db: Database | None = None) -> None:
    _col(db).update_one(
        {"_id": qr_id},
        {"$inc": {"scan_count": 1}, "$set": {"updated_at": utc_now()}},
    )
