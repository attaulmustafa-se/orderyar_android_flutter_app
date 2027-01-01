"""Pydantic models for the `orders` collection."""

from datetime import datetime
from typing import Optional

from pydantic import BaseModel, ConfigDict, Field

from app.utils.constants import (
    CancellationRequestStatus,
    DEFAULT_CURRENCY,
    OrderSource,
    OrderStatus,
    OrderType,
    PaymentStatus,
)


class OrderCustomerSnapshot(BaseModel):
    """Customer contact snapshot stored on an order."""

    name: str = Field(..., min_length=1, max_length=120)
    email: Optional[str] = Field(default=None, max_length=255)
    phone: Optional[str] = Field(default=None, max_length=30)


class SelectedAddonRequest(BaseModel):
    """Client sends ONLY group/option names — backend looks up extra_price from MongoDB."""

    model_config = ConfigDict(extra="ignore")

    group_name: str = Field(..., min_length=1, max_length=80)
    option_name: str = Field(..., min_length=1, max_length=80)


class OrderItemRequest(BaseModel):
    """Minimal item request from client/AI.

    Extra fields like `price`, `unit_price`, or `line_total` are strictly ignored
    so the backend always computes totals from MongoDB values.
    """

    model_config = ConfigDict(extra="ignore")

    menu_item_id: str
    quantity: int = Field(..., ge=1, le=100)
    notes: Optional[str] = Field(default=None, max_length=200)
    selected_addons: list[SelectedAddonRequest] = Field(default_factory=list, max_length=20)


class DeliveryLocation(BaseModel):
    """Customer delivery location snapshot used for dispatch and admin heatmap analytics."""

    model_config = ConfigDict(extra="ignore")

    area_label: Optional[str] = Field(default=None, max_length=100)
    address_text: Optional[str] = Field(default=None, max_length=350)
    lat: Optional[float] = Field(default=None, ge=-90, le=90)
    lng: Optional[float] = Field(default=None, ge=-180, le=180)


class OrderCreateRequest(BaseModel):
    """Request payload for creating an order (prices/discounts/totals never accepted from client)."""

    model_config = ConfigDict(extra="ignore")

    items: list[OrderItemRequest] = Field(..., min_length=1, max_length=30)
    payment_status: PaymentStatus = PaymentStatus.SIMULATED_UNPAID
    source: OrderSource = OrderSource.CART
    order_type: OrderType = OrderType.TAKEAWAY
    table_number: Optional[str] = Field(default=None, max_length=20)
    qr_token: Optional[str] = Field(default=None, max_length=100)
    voucher_code: Optional[str] = Field(default=None, max_length=32)
    notes: Optional[str] = Field(default=None, max_length=400)
    delivery_location: Optional[DeliveryLocation] = None


class OrderStatusUpdateRequest(BaseModel):
    """Admin payload to transition an order status."""

    status: OrderStatus
    note: Optional[str] = Field(default=None, max_length=250)


class OrderItemSnapshot(BaseModel):
    """Item line stored on an order with live unit price locked at order time."""

    menu_item_id: str
    name: str
    unit_price: float = Field(..., ge=0)
    quantity: int = Field(..., ge=1)
    line_total: float = Field(..., ge=0)
    notes: Optional[str] = None
    selected_addons: list[dict] = Field(default_factory=list)


class OrderStatusHistoryEntry(BaseModel):
    """Audit trail entry for status transitions."""

    status: OrderStatus
    changed_at: datetime
    note: Optional[str] = None


class OrderResponse(BaseModel):
    """Serialized order document."""

    id: str
    order_number: str
    customer_id: Optional[str] = None
    customer: OrderCustomerSnapshot
    items: list[OrderItemSnapshot]
    subtotal: float = Field(..., ge=0)
    delivery_fee: float = Field(default=0.0, ge=0)
    tax_rate: float = Field(..., ge=0)
    tax_amount: float = Field(..., ge=0)
    discount_amount: float = Field(default=0.0, ge=0)
    voucher_code: Optional[str] = None
    total: float = Field(..., ge=0)
    currency: str = DEFAULT_CURRENCY
    payment_status: PaymentStatus = PaymentStatus.SIMULATED_UNPAID
    status: OrderStatus = OrderStatus.PENDING
    source: OrderSource = OrderSource.CART
    order_type: OrderType = OrderType.TAKEAWAY
    table_number: Optional[str] = None
    qr_token: Optional[str] = None
    cancellation_status: CancellationRequestStatus = CancellationRequestStatus.NO_REQUEST
    notes: Optional[str] = None
    delivery_location: Optional[DeliveryLocation] = None
    estimated_minutes: Optional[int] = Field(default=None, ge=0)
    status_history: list[OrderStatusHistoryEntry] = Field(default_factory=list)
    created_at: datetime
    updated_at: datetime
