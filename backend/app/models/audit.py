"""Pydantic schemas for readable admin activity / audit logs."""

from datetime import datetime
from typing import Any

from pydantic import BaseModel, Field


class AuditLogResponse(BaseModel):
    """Single human-readable activity log entry."""

    id: str
    module: str
    action: str
    summary: str
    entity_type: str | None = None
    entity_id: str | None = None
    actor_id: str | None = None
    actor_name: str
    actor_email: str | None = None
    actor_role: str
    details: dict[str, Any] = Field(default_factory=dict)
    created_at: datetime


class AuditLogListResponse(BaseModel):
    """Paginated response returned by GET /api/v1/admin/activity."""

    items: list[AuditLogResponse]
    total: int
    limit: int
    skip: int
