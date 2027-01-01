"""REST routes for customer notifications and admin marketing/loyalty broadcasts."""

from typing import Any

from fastapi import APIRouter, Depends, Query, status
from pymongo.database import Database

from app.core.deps import get_current_user, get_db, require_admin
from app.models.notification import (
    NotificationBroadcastRequest,
    NotificationBroadcastResponse,
    NotificationResponse,
)
from app.services import notification_service

router = APIRouter()


@router.get("/notifications/my", response_model=list[NotificationResponse])
def get_my_notifications(
    limit: int = Query(default=50, ge=1, le=100),
    current_user: dict[str, Any] = Depends(get_current_user),
    db: Database = Depends(get_db),
) -> list[NotificationResponse]:
    return notification_service.list_for_user(current_user["_id"], limit=limit, db=db)


@router.get("/notifications/my/unread-count")
def get_my_unread_count(
    current_user: dict[str, Any] = Depends(get_current_user),
    db: Database = Depends(get_db),
) -> dict[str, int]:
    return {"unread": notification_service.unread_count(current_user["_id"], db=db)}


@router.patch("/notifications/{notification_id}/read")
def mark_notification_read(
    notification_id: str,
    current_user: dict[str, Any] = Depends(get_current_user),
    db: Database = Depends(get_db),
) -> dict[str, bool]:
    ok = notification_service.mark_read(notification_id, current_user["_id"], db=db)
    return {"updated": ok}


@router.post("/notifications/read-all")
def mark_all_notifications_read(
    current_user: dict[str, Any] = Depends(get_current_user),
    db: Database = Depends(get_db),
) -> dict[str, int]:
    count = notification_service.mark_all_read(current_user["_id"], db=db)
    return {"updated": count}


@router.post(
    "/admin/notifications/broadcast",
    response_model=NotificationBroadcastResponse,
    status_code=status.HTTP_201_CREATED,
)
def broadcast_notification(
    payload: NotificationBroadcastRequest,
    admin: dict[str, Any] = Depends(require_admin),
    db: Database = Depends(get_db),
) -> NotificationBroadcastResponse:
    res = notification_service.broadcast_campaign(payload, admin=admin, db=db)
    return NotificationBroadcastResponse(**res)


@router.get("/admin/notifications/campaigns")
def list_notification_campaigns(
    _admin: dict[str, Any] = Depends(require_admin),
    db: Database = Depends(get_db),
) -> list[dict[str, Any]]:
    return notification_service.list_recent_campaigns(db=db)
