"""REST routes for customer order reviews, food ratings, and AI chat feedback."""

from typing import Any, Literal

from fastapi import APIRouter, Depends, Query, status
from pymongo.database import Database

from app.core.deps import get_current_user, get_db, require_admin
from app.models.feedback import (
    AdminFeedbackSummary,
    AiFeedbackCreate,
    FeedbackResponse,
    OrderFeedbackCreate,
)
from app.services import feedback_service

router = APIRouter()


@router.post(
    "/orders/{order_ref}/feedback",
    response_model=FeedbackResponse,
    status_code=status.HTTP_201_CREATED,
)
def submit_order_feedback(
    order_ref: str,
    payload: OrderFeedbackCreate,
    current_user: dict[str, Any] = Depends(get_current_user),
    db: Database = Depends(get_db),
) -> FeedbackResponse:
    """Submit overall & dish-level star ratings for a completed order (owner only)."""
    return feedback_service.submit_order_feedback(order_ref, payload, current_user=current_user, db=db)


@router.get("/feedback/my", response_model=list[FeedbackResponse], status_code=status.HTTP_200_OK)
def get_my_feedback(
    current_user: dict[str, Any] = Depends(get_current_user),
    db: Database = Depends(get_db),
) -> list[FeedbackResponse]:
    """Return all order reviews submitted by the current customer."""
    return feedback_service.list_my_order_feedback(current_user=current_user, db=db)


@router.post(
    "/agent/feedback",
    response_model=FeedbackResponse,
    status_code=status.HTTP_201_CREATED,
)
def submit_ai_feedback(
    payload: AiFeedbackCreate,
    current_user: dict[str, Any] = Depends(get_current_user),
    db: Database = Depends(get_db),
) -> FeedbackResponse:
    """Submit helpful / not-helpful feedback on an AI assistant reply."""
    return feedback_service.submit_ai_feedback(payload, current_user=current_user, db=db)


@router.get(
    "/admin/feedback",
    response_model=AdminFeedbackSummary,
    status_code=status.HTTP_200_OK,
)
def get_admin_feedback(
    feedback_type: Literal["order", "ai_chat"] | None = Query(default=None),
    limit: int = Query(default=100, ge=1, le=200),
    _admin: dict[str, Any] = Depends(require_admin),
    db: Database = Depends(get_db),
) -> AdminFeedbackSummary:
    """Return customer order reviews, food ratings, and AI chat feedback summary (admin only)."""
    return feedback_service.get_admin_feedback_summary(
        feedback_type=feedback_type,
        limit=limit,
        db=db,
    )
