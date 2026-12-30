"""Pydantic schemas for customer order reviews, food ratings, and AI chat feedback."""

from datetime import datetime
from typing import Literal

from pydantic import BaseModel, Field


class FoodItemRating(BaseModel):
    menu_item_id: str = Field(..., min_length=1, max_length=64)
    name: str = Field(..., min_length=1, max_length=160)
    rating: int = Field(..., ge=1, le=5)


class OrderFeedbackCreate(BaseModel):
    rating: int = Field(..., ge=1, le=5)
    food_ratings: list[FoodItemRating] = Field(default_factory=list, max_length=30)
    comment: str | None = Field(default=None, max_length=500)


class AiFeedbackCreate(BaseModel):
    session_id: str = Field(..., min_length=2, max_length=120)
    helpful: bool
    rating: int | None = Field(default=None, ge=1, le=5)
    message_snippet: str | None = Field(default=None, max_length=260)
    comment: str | None = Field(default=None, max_length=500)


class FeedbackResponse(BaseModel):
    id: str
    feedback_type: Literal["order", "ai_chat"]
    customer_id: str
    customer_name: str
    customer_email: str | None = None
    order_id: str | None = None
    order_number: str | None = None
    session_id: str | None = None
    message_snippet: str | None = None
    rating: int
    helpful: bool | None = None
    food_ratings: list[FoodItemRating] = Field(default_factory=list)
    comment: str | None = None
    created_at: datetime


class AdminFeedbackSummary(BaseModel):
    avg_order_rating: float = 0.0
    total_order_reviews: int = 0
    five_star_count: int = 0
    ai_total_feedback: int = 0
    ai_helpful_count: int = 0
    ai_helpful_percent: float = 0.0
    items: list[FeedbackResponse] = Field(default_factory=list)
