"""PyMongo repository for `uploaded_images` metadata (never stores raw image binary)."""

from typing import Any

from bson import ObjectId
from pymongo.collection import Collection
from pymongo.database import Database

from app.core.database import get_database
from app.utils.constants import CollectionName
from app.utils.helpers import to_object_id, utc_now


def _col(db: Database | None = None) -> Collection[dict[str, Any]]:
    return (db if db is not None else get_database())[CollectionName.UPLOADED_IMAGES.value]


def create_image_record(
    *,
    filename: str,
    original_filename: str,
    mime_type: str,
    size_bytes: int,
    width: int | None,
    height: int | None,
    image_url: str,
    storage_backend: str = "local",
    uploaded_by: ObjectId | None = None,
    db: Database | None = None,
) -> dict[str, Any]:
    doc: dict[str, Any] = {
        "filename": filename,
        "original_filename": original_filename,
        "mime_type": mime_type,
        "size_bytes": int(size_bytes),
        "width": int(width) if width is not None else None,
        "height": int(height) if height is not None else None,
        "image_url": image_url,
        "storage_backend": storage_backend,
        "uploaded_by": uploaded_by,
        "created_at": utc_now(),
    }
    res = _col(db).insert_one(doc)
    doc["_id"] = res.inserted_id
    return doc


def get_by_id(image_id: str | ObjectId, db: Database | None = None) -> dict[str, Any] | None:
    return _col(db).find_one({"_id": to_object_id(image_id, "image_id")})


def delete_by_id(image_id: str | ObjectId, db: Database | None = None) -> dict[str, Any] | None:
    return _col(db).find_one_and_delete({"_id": to_object_id(image_id, "image_id")})
