"""Pydantic schemas for admin-controlled order cancellation requests."""

from datetime import datetime
from typing import Optional

from pydantic import BaseModel, Field

from app.utils.constants import CancellationRequestStatus, OrderStatus


class CancellationRequestCreate(BaseModel):
    """Customer request to cancel an existing order (never cancels immediately)."""

    reason: str = Field(..., min_length=2, max_length=120)
    custom_reason: Optional[str] = Field(default=None, max_length=300)


class CancellationDecisionRequest(BaseModel):
    """Admin decision payload for approving or rejecting a cancellation request."""

    note: Optional[str] = Field(default=None, max_length=300)


class CancellationRequestResponse(BaseModel):
    """Serialized cancellation request with order & customer snapshot."""

    id: str
    order_id: str
    order_number: str
    customer_id: str
    customer_name: str
    customer_email: Optional[str] = None
    order_amount: float = Field(..., ge=0)
    currency: str = "PKR"
    order_status_at_request: OrderStatus
    current_order_status: Optional[OrderStatus] = None
    reason: str
    custom_reason: Optional[str] = None
    status: CancellationRequestStatus
    admin_note: Optional[str] = None
    reviewed_by_id: Optional[str] = None
    reviewed_by_name: Optional[str] = None
    reviewed_at: Optional[datetime] = None
    stock_restored: bool = False
    created_at: datetime
    updated_at: datetime
