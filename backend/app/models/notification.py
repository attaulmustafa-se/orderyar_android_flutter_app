"""Pydantic models for customer order-tracking, loyalty & marketing notifications."""

from datetime import datetime
from typing import Literal, Optional

from pydantic import BaseModel, Field

NotificationKind = Literal["order", "marketing", "loyalty", "system"]


class NotificationResponse(BaseModel):
    id: str
    user_id: Optional[str] = None
    title: str
    body: str
    kind: NotificationKind = "system"
    order_number: Optional[str] = None
    promo_code: Optional[str] = None
    is_read: bool = False
    created_at: datetime


class NotificationBroadcastRequest(BaseModel):
    """Admin campaign payload sent to all customers."""

    title: str = Field(..., min_length=2, max_length=100)
    body: str = Field(..., min_length=4, max_length=400)
    kind: Literal["marketing", "loyalty", "system"] = "marketing"
    promo_code: Optional[str] = Field(default=None, max_length=32)


class NotificationBroadcastResponse(BaseModel):
    sent_count: int
    title: str
    kind: str
    created_at: datetime
