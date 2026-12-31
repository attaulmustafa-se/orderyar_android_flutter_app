"""PyMongo repository for the `users` collection."""

from typing import Any

from pymongo.collection import Collection
from pymongo.database import Database
from pymongo.errors import DuplicateKeyError

from app.core.database import get_database
from app.utils.constants import CollectionName, UserRole
from app.utils.exceptions import ConflictError
from app.utils.helpers import to_object_id, utc_now


def _col(db: Database | None = None) -> Collection[dict[str, Any]]:
    return (db if db is not None else get_database())[CollectionName.USERS.value]


def create_user(
    *,
    name: str,
    email: str,
    password_hash: str,
    role: UserRole = UserRole.CUSTOMER,
    phone: str | None = None,
    is_active: bool = True,
    db: Database | None = None,
) -> dict[str, Any]:
    now = utc_now()
    doc: dict[str, Any] = {
        "name": name.strip(),
        "email": email.strip().lower(),
        "phone": phone.strip() if phone else None,
        "password_hash": password_hash,
        "role": role.value if isinstance(role, UserRole) else role,
        "is_active": is_active,
        "created_at": now,
        "updated_at": now,
    }
    try:
        result = _col(db).insert_one(doc)
    except DuplicateKeyError as exc:
        raise ConflictError(f"User with email '{doc['email']}' already exists.") from exc
    doc["_id"] = result.inserted_id
    return doc


def get_user_by_id(user_id: str, db: Database | None = None) -> dict[str, Any] | None:
    return _col(db).find_one({"_id": to_object_id(user_id, "user_id")})


def get_user_by_email(email: str, db: Database | None = None) -> dict[str, Any] | None:
    return _col(db).find_one({"email": email.strip().lower()})


def list_users(role: UserRole | None = None, db: Database | None = None) -> list[dict[str, Any]]:
    query: dict[str, Any] = {}
    if role is not None:
        query["role"] = role.value
    return list(_col(db).find(query).sort("created_at", -1))


def update_user_language(
    user_id: str,
    language_code: str,
    db: Database | None = None,
) -> dict[str, Any] | None:
    """Persist a user's preferred UI/AI language code (`en`, `ur`, `roman_ur`)."""
    from pymongo import ReturnDocument

    return _col(db).find_one_and_update(
        {"_id": to_object_id(user_id, "user_id")},
        {"$set": {"preferred_language": language_code, "updated_at": utc_now()}},
        return_document=ReturnDocument.AFTER,
    )


def update_user_profile(
    user_id: str,
    *,
    name: str | None = None,
    phone: str | None = None,
    db: Database | None = None,
) -> dict[str, Any] | None:
    """Update a user's display name and/or phone number safely."""
    from pymongo import ReturnDocument

    updates: dict[str, Any] = {"updated_at": utc_now()}
    if name is not None and name.strip():
        updates["name"] = name.strip()
    if phone is not None:
        updates["phone"] = phone.strip() if phone.strip() else None
    return _col(db).find_one_and_update(
        {"_id": to_object_id(user_id, "user_id")},
        {"$set": updates},
        return_document=ReturnDocument.AFTER,
    )


def update_password_hash(
    user_id: str,
    password_hash: str,
    db: Database | None = None,
) -> bool:
    """Update a user's bcrypt password hash and timestamp."""
    result = _col(db).update_one(
        {"_id": to_object_id(user_id, "user_id")},
        {"$set": {"password_hash": password_hash, "updated_at": utc_now()}},
    )
    return result.matched_count == 1
