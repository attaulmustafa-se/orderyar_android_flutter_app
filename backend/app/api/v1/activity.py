"""Admin-only readable activity / audit log REST routes."""

from typing import Any

from fastapi import APIRouter, Depends, Query, status
from pymongo.database import Database

from app.core.deps import get_db, require_admin
from app.models.audit import AuditLogListResponse
from app.services import audit_service

router = APIRouter()


@router.get("/admin/activity", response_model=AuditLogListResponse, status_code=status.HTTP_200_OK)
def get_admin_activity(
    module: str | None = Query(default=None, description="Filter by module (menu, inventory, orders, cancellations, vouchers, qr, uploads, auth)."),
    action: str | None = Query(default=None, description="Filter by exact action code."),
    search: str | None = Query(default=None, description="Search readable summary, actor, or entity ID."),
    limit: int = Query(default=50, ge=1, le=200),
    skip: int = Query(default=0, ge=0),
    _admin: dict[str, Any] = Depends(require_admin),
    db: Database = Depends(get_db),
) -> AuditLogListResponse:
    """Retrieve paginated, timestamped, human-readable activity logs (admin only)."""
    return audit_service.list_audit_logs(
        module=module,
        action=action,
        search=search,
        limit=limit,
        skip=skip,
        db=db,
    )
