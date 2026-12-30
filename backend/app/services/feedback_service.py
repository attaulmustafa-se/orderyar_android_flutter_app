"""Business logic for order reviews, dish ratings, and AI chat feedback."""

from __future__ import annotations

from typing import Any

from bson import ObjectId
from bson.errors import InvalidId
from pymongo.database import Database

from app.core.security import AuthorizationError
from app.models.feedback import (
    AdminFeedbackSummary,
    AiFeedbackCreate,
    FeedbackResponse,
    FoodItemRating,
    OrderFeedbackCreate,
)
from app.repositories import feedback_repo, order_repo
from app.services import audit_service
from app.utils.constants import OrderStatus, UserRole
from app.utils.exceptions import ConflictError, NotFoundError, ValidationError


def _to_response(doc: dict[str, Any]) -> FeedbackResponse:
    return FeedbackResponse(
        id=str(doc["_id"]),
        feedback_type=doc["feedback_type"],
        customer_id=str(doc["customer_id"]),
        customer_name=doc["customer_name"],
        customer_email=doc.get("customer_email"),
        order_id=str(doc["order_id"]) if doc.get("order_id") else None,
        order_number=doc.get("order_number"),
        session_id=doc.get("session_id"),
        message_snippet=doc.get("message_snippet"),
        rating=int(doc["rating"]),
        helpful=doc.get("helpful"),
        food_ratings=[FoodItemRating(**fr) for fr in (doc.get("food_ratings") or [])],
        comment=doc.get("comment"),
        created_at=doc["created_at"],
    )


def _resolve_order(order_ref: str, db: Database | None = None) -> dict[str, Any]:
    doc: dict[str, Any] | None = None
    try:
        ObjectId(order_ref)
        doc = order_repo.get_order_by_id(order_ref, db=db)
    except (InvalidId, ValidationError):
        doc = order_repo.get_order_by_number(order_ref, db=db)
    if doc is None:
        raise NotFoundError(f"Order '{order_ref}' not found.")
    return doc


def submit_order_feedback(
    order_ref: str,
    payload: OrderFeedbackCreate,
    current_user: dict[str, Any],
    db: Database | None = None,
) -> FeedbackResponse:
    order_doc = _resolve_order(order_ref, db=db)
    is_admin = current_user.get("role") == UserRole.ADMIN.value
    if not is_admin and order_doc.get("customer_id") != current_user["_id"]:
        raise AuthorizationError("You can only review your own orders.")
    if order_doc.get("status") != OrderStatus.COMPLETED.value:
        raise ConflictError("You can rate an order once it has been delivered or served.")
    if feedback_repo.get_by_order_id(order_doc["_id"], db=db) is not None:
        raise ConflictError("You have already submitted feedback for this order.")

    doc = feedback_repo.create_feedback(
        feedback_type="order",
        customer_id=current_user["_id"],
        customer_name=current_user["name"],
        customer_email=current_user.get("email"),
        order_id=order_doc["_id"],
        order_number=order_doc["order_number"],
        rating=payload.rating,
        food_ratings=[fr.model_dump() for fr in payload.food_ratings],
        comment=payload.comment,
        db=db,
    )
    audit_service.log_event(
        module="feedback",
        action="feedback.order_submitted",
        summary=f"{current_user['name']} rated {order_doc['order_number']} ({payload.rating}/5 stars)",
        actor=current_user,
        entity_type="order",
        entity_id=order_doc["order_number"],
        details={"rating": payload.rating, "dish_count": len(payload.food_ratings)},
        db=db,
    )
    return _to_response(doc)


def submit_ai_feedback(
    payload: AiFeedbackCreate,
    current_user: dict[str, Any],
    db: Database | None = None,
) -> FeedbackResponse:
    rating = payload.rating if payload.rating is not None else (5 if payload.helpful else 2)
    doc = feedback_repo.create_feedback(
        feedback_type="ai_chat",
        customer_id=current_user["_id"],
        customer_name=current_user["name"],
        customer_email=current_user.get("email"),
        session_id=payload.session_id.strip(),
        message_snippet=payload.message_snippet.strip()[:260] if payload.message_snippet else None,
        helpful=payload.helpful,
        rating=rating,
        comment=payload.comment,
        db=db,
    )
    label = "Helpful" if payload.helpful else "Needs improvement"
    audit_service.log_event(
        module="feedback",
        action="feedback.ai_submitted",
        summary=f"{current_user['name']} rated AI chat as {label}",
        actor=current_user,
        entity_type="ai_chat",
        entity_id=payload.session_id.strip(),
        details={"helpful": payload.helpful, "rating": rating},
        db=db,
    )
    return _to_response(doc)


def list_my_order_feedback(current_user: dict[str, Any], db: Database | None = None) -> list[FeedbackResponse]:
    docs = feedback_repo.list_customer_order_feedback(current_user["_id"], db=db)
    return [_to_response(d) for d in docs]


def get_admin_feedback_summary(
    *,
    feedback_type: str | None = None,
    limit: int = 100,
    db: Database | None = None,
) -> AdminFeedbackSummary:
    all_order = feedback_repo.list_all_feedback(feedback_type="order", limit=500, db=db)
    all_ai = feedback_repo.list_all_feedback(feedback_type="ai_chat", limit=500, db=db)
    filtered = (
        feedback_repo.list_all_feedback(feedback_type=feedback_type, limit=limit, db=db)
        if feedback_type in {"order", "ai_chat"}
        else feedback_repo.list_all_feedback(feedback_type=None, limit=limit, db=db)
    )

    total_order = len(all_order)
    avg_order = round(sum(int(d["rating"]) for d in all_order) / total_order, 2) if total_order else 0.0
    five_stars = sum(1 for d in all_order if int(d["rating"]) == 5)

    ai_total = len(all_ai)
    ai_helpful = sum(1 for d in all_ai if d.get("helpful") is True)
    ai_pct = round((ai_helpful / ai_total) * 100.0, 1) if ai_total else 0.0

    return AdminFeedbackSummary(
        avg_order_rating=avg_order,
        total_order_reviews=total_order,
        five_star_count=five_stars,
        ai_total_feedback=ai_total,
        ai_helpful_count=ai_helpful,
        ai_helpful_percent=ai_pct,
        items=[_to_response(d) for d in filtered],
    )
