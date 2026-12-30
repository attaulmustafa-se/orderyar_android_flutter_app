"""Shared helper utilities for timestamps, ObjectIds, slugs, and formatting."""

from datetime import datetime, timezone
import re
from typing import Any

from bson import ObjectId
from bson.errors import InvalidId

from app.utils.exceptions import ValidationError


def utc_now() -> datetime:
    """Return the current UTC timezone-aware datetime."""
    return datetime.now(timezone.utc)


def to_object_id(value: str | ObjectId, field_name: str = "id") -> ObjectId:
    """Convert a string or ObjectId into a valid BSON ObjectId."""
    if isinstance(value, ObjectId):
        return value
    try:
        return ObjectId(str(value))
    except (InvalidId, TypeError) as exc:
        raise ValidationError(f"Invalid ObjectId for '{field_name}': {value!r}") from exc


def slugify(text: str) -> str:
    """Create a URL-safe lowercase slug from a display name."""
    cleaned = re.sub(r"[^a-zA-Z0-9\s-]", "", text).strip().lower()
    return re.sub(r"[\s_-]+", "-", cleaned)


def serialize_mongo_doc(doc: dict[str, Any] | None) -> dict[str, Any] | None:
    """Recursively convert ObjectId values in a MongoDB document to strings."""
    if doc is None:
        return None
    result: dict[str, Any] = {}
    for key, value in doc.items():
        if isinstance(value, ObjectId):
            result[key] = str(value)
        elif isinstance(value, list):
            result[key] = [
                serialize_mongo_doc(item)
                if isinstance(item, dict)
                else str(item)
                if isinstance(item, ObjectId)
                else item
                for item in value
            ]
        elif isinstance(value, dict):
            result[key] = serialize_mongo_doc(value)
        else:
            result[key] = value
    return result


def format_pkr(amount: float) -> str:
    """Format a numeric amount as PKR currency string."""
    return f"Rs. {amount:,.0f}" if float(amount).is_integer() else f"Rs. {amount:,.2f}"
