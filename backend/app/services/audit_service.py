"""Safe, human-readable activity / audit logging service."""

from __future__ import annotations

from typing import Any

from bson import ObjectId
from pymongo.database import Database

from app.models.audit import AuditLogListResponse, AuditLogResponse
from app.repositories import audit_repo

# Keys that must NEVER be persisted inside audit log metadata
_REDACTED_KEYS = {"password", "password_hash", "token", "access_token", "jwt", "secret", "api_key"}


def _sanitize_details(details: dict[str, Any] | None) -> dict[str, Any]:
    if not details:
        return {}
    clean: dict[str, Any] = {}
    for k, v in details.items():
        if str(k).lower() in _REDACTED_KEYS:
            continue
        if isinstance(v, (str, int, float, bool)) or v is None:
            clean[str(k)] = v
        elif isinstance(v, list):
            clean[str(k)] = [str(item) for item in v[:20]]
        elif isinstance(v, dict):
            clean[str(k)] = {
                str(ik): str(iv) if not isinstance(iv, (str, int, float, bool, type(None))) else iv
                for ik, iv in v.items()
                if str(ik).lower() not in _REDACTED_KEYS
            }
        else:
            clean[str(k)] = str(v)
    return clean


def log_event(
    *,
    module: str,
    action: str,
    summary: str,
    actor: dict[str, Any] | None = None,
    entity_type: str | None = None,
    entity_id: str | None = None,
    details: dict[str, Any] | None = None,
    db: Database | None = None,
) -> None:
    """Append a readable audit log entry without ever blocking the primary action."""
    try:
        raw_id = actor.get("_id") if actor else None
        actor_oid = raw_id if isinstance(raw_id, ObjectId) else None
        actor_name = str(actor.get("name") or "System").strip() if actor else "System"
        actor_email = str(actor.get("email")).strip() if (actor and actor.get("email")) else None
        actor_role = str(actor.get("role") or "system").strip() if actor else "system"

        audit_repo.create_log(
            module=module.strip().lower(),
            action=action.strip().lower(),
            summary=summary.strip()[:400],
            actor_name=actor_name[:120],
            actor_email=actor_email[:160] if actor_email else None,
            actor_role=actor_role[:40],
            actor_id=actor_oid,
            entity_type=entity_type,
            entity_id=str(entity_id) if entity_id is not None else None,
            details=_sanitize_details(details),
            db=db,
        )
    except Exception:
        # Audit logging must never break orders, inventory updates, or auth flows
        return


def to_response(doc: dict[str, Any]) -> AuditLogResponse:
    return AuditLogResponse(
        id=str(doc["_id"]),
        module=doc["module"],
        action=doc["action"],
        summary=doc["summary"],
        entity_type=doc.get("entity_type"),
        entity_id=doc.get("entity_id"),
        actor_id=str(doc["actor_id"]) if doc.get("actor_id") else None,
        actor_name=doc["actor_name"],
        actor_email=doc.get("actor_email"),
        actor_role=doc["actor_role"],
        details=doc.get("details") or {},
        created_at=doc["created_at"],
    )


def list_audit_logs(
    *,
    module: str | None = None,
    action: str | None = None,
    search: str | None = None,
    limit: int = 50,
    skip: int = 0,
    db: Database | None = None,
) -> AuditLogListResponse:
    items = audit_repo.list_logs(
        module=module,
        action=action,
        search=search,
        limit=limit,
        skip=skip,
        db=db,
    )
    total = audit_repo.count_logs(module=module, action=action, search=search, db=db)
    return AuditLogListResponse(
        items=[to_response(doc) for doc in items],
        total=total,
        limit=limit,
        skip=skip,
    )
