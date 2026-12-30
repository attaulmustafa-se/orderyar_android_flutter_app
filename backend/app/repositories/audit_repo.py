"""MongoDB repository for immutable `audit_logs` records."""

from __future__ import annotations

import re
from typing import Any

from bson import ObjectId
from pymongo import DESCENDING
from pymongo.database import Database

from app.core.database import get_database
from app.utils.constants import CollectionName
from app.utils.helpers import utc_now


def _col(db: Database | None = None):
    target = db if db is not None else get_database()
    return target[CollectionName.AUDIT_LOGS.value]


def create_log(
    *,
    module: str,
    action: str,
    summary: str,
    actor_name: str,
    actor_role: str,
    actor_id: ObjectId | None = None,
    actor_email: str | None = None,
    entity_type: str | None = None,
    entity_id: str | None = None,
    details: dict[str, Any] | None = None,
    db: Database | None = None,
) -> dict[str, Any]:
    doc: dict[str, Any] = {
        "module": module,
        "action": action,
        "summary": summary,
        "entity_type": entity_type,
        "entity_id": entity_id,
        "actor_id": actor_id,
        "actor_name": actor_name,
        "actor_email": actor_email,
        "actor_role": actor_role,
        "details": details or {},
        "created_at": utc_now(),
    }
    res = _col(db).insert_one(doc)
    doc["_id"] = res.inserted_id
    return doc


def _build_filter(
    *,
    module: str | None = None,
    action: str | None = None,
    search: str | None = None,
) -> dict[str, Any]:
    query: dict[str, Any] = {}
    if module and module.strip():
        query["module"] = module.strip().lower()
    if action and action.strip():
        query["action"] = action.strip().lower()
    if search and search.strip():
        escaped = re.escape(search.strip())
        regex = {"$regex": escaped, "$options": "i"}
        query["$or"] = [
            {"summary": regex},
            {"actor_name": regex},
            {"actor_email": regex},
            {"action": regex},
            {"entity_id": regex},
        ]
    return query


def list_logs(
    *,
    module: str | None = None,
    action: str | None = None,
    search: str | None = None,
    limit: int = 50,
    skip: int = 0,
    db: Database | None = None,
) -> list[dict[str, Any]]:
    query = _build_filter(module=module, action=action, search=search)
    cursor = _col(db).find(query).sort("created_at", DESCENDING).skip(skip).limit(limit)
    return list(cursor)


def count_logs(
    *,
    module: str | None = None,
    action: str | None = None,
    search: str | None = None,
    db: Database | None = None,
) -> int:
    query = _build_filter(module=module, action=action, search=search)
    return _col(db).count_documents(query)
