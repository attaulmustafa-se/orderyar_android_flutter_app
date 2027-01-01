"""Pydantic schemas for the AI Ordering Agent API, drafts, and tool arguments."""

import re
from datetime import datetime
from typing import Any, Literal, Optional

from pydantic import BaseModel, ConfigDict, Field, field_validator

from app.models.order import OrderResponse
from app.utils.constants import LanguageCode, OrderStatus, OrderType, PaymentStatus

_SESSION_ID_RE = re.compile(r"^[a-zA-Z0-9_-]{3,80}$")
_DRAFT_ID_RE = re.compile(r"^drf-[a-f0-9]{12}$")


# ---------------------------------------------------------------------------
# API Request / Response Schemas
# ---------------------------------------------------------------------------

class AgentChatRequest(BaseModel):
    """Natural-language customer or staff message sent to the AI ordering agent."""

    model_config = ConfigDict(extra="ignore")

    message: str = Field(..., min_length=1, max_length=1000)
    session_id: Optional[str] = Field(default=None, min_length=3, max_length=80)
    language: Optional[LanguageCode] = Field(default=None)
    order_type: Optional[OrderType] = Field(default=None)
    table_number: Optional[str] = Field(default=None, max_length=20)

    @field_validator("message")
    @classmethod
    def sanitize_message(cls, value: str) -> str:
        cleaned = value.replace("\x00", "").strip()
        if not cleaned:
            raise ValueError("Message cannot be empty.")
        return cleaned

    @field_validator("session_id")
    @classmethod
    def validate_session_id(cls, value: Optional[str]) -> Optional[str]:
        if value is None:
            return None
        cleaned = value.strip()
        if not _SESSION_ID_RE.match(cleaned):
            raise ValueError("Invalid session_id format.")
        return cleaned


class AgentConfirmDraftRequest(BaseModel):
    """Explicit customer confirmation payload to convert a saved draft into an order."""

    model_config = ConfigDict(extra="ignore")

    session_id: str = Field(..., min_length=3, max_length=80)
    draft_id: str = Field(..., min_length=6, max_length=40)
    payment_status: PaymentStatus = PaymentStatus.CASH_ON_PICKUP
    order_type: Optional[OrderType] = None
    table_number: Optional[str] = Field(default=None, max_length=20)
    qr_token: Optional[str] = Field(default=None, max_length=100)
    voucher_code: Optional[str] = Field(default=None, max_length=32)
    notes: Optional[str] = Field(default=None, max_length=400)

    @field_validator("session_id")
    @classmethod
    def validate_session_id(cls, value: str) -> str:
        cleaned = value.strip()
        if not _SESSION_ID_RE.match(cleaned):
            raise ValueError("Invalid session_id format.")
        return cleaned

    @field_validator("draft_id")
    @classmethod
    def validate_draft_id(cls, value: str) -> str:
        cleaned = value.strip()
        if not _DRAFT_ID_RE.match(cleaned):
            raise ValueError("Invalid draft_id format.")
        return cleaned


class DraftOrderItem(BaseModel):
    """Verified draft line item sourced strictly from MongoDB."""

    menu_item_id: str
    name: str
    unit_price: float = Field(..., ge=0)
    quantity: int = Field(..., ge=1)
    line_total: float = Field(..., ge=0)
    notes: Optional[str] = Field(default=None, max_length=200)
    in_stock: bool = True
    available_stock: int = Field(..., ge=0)
    is_available: bool = True


class DraftAlternative(BaseModel):
    """Grounded alternative dish fetched from MongoDB."""

    menu_item_id: str
    name: str
    category_name: Optional[str] = None
    price: float = Field(..., ge=0)
    stock_quantity: int = Field(..., ge=0)
    reason: str


class OrderDraft(BaseModel):
    """Server-side order proposal awaiting explicit customer confirmation."""

    draft_id: str
    status: Literal["awaiting_confirmation", "confirming", "confirmed", "discarded"] = (
        "awaiting_confirmation"
    )
    items: list[DraftOrderItem] = Field(default_factory=list)
    subtotal: float = Field(..., ge=0)
    delivery_fee: float = Field(default=0.0, ge=0)
    tax_rate: float = Field(..., ge=0)
    tax_amount: float = Field(..., ge=0)
    discount_amount: float = Field(default=0.0, ge=0)
    voucher_code: Optional[str] = None
    voucher_error: Optional[str] = None
    total: float = Field(..., ge=0)
    currency: str = "PKR"
    order_type: OrderType = OrderType.TAKEAWAY
    table_number: Optional[str] = None
    order_notes: Optional[str] = None
    budget: Optional[float] = Field(default=None, ge=0)
    within_budget: Optional[bool] = None
    budget_difference: Optional[float] = None
    has_stock_issues: bool = False
    can_confirm: bool = False
    alternatives: list[DraftAlternative] = Field(default_factory=list)
    confirmed_order_number: Optional[str] = None
    created_at: datetime


class ToolExecutionRecord(BaseModel):
    """Audit record of a backend tool invoked during a chat turn."""

    tool_name: str
    arguments: dict[str, Any] = Field(default_factory=dict)
    ok: bool = True


class AgentMessageEntry(BaseModel):
    """Stored chat turn in an agent session."""

    role: Literal["user", "assistant"]
    text: str
    created_at: datetime
    tools_used: list[ToolExecutionRecord] = Field(default_factory=list)


class SuggestedMenuItemCard(BaseModel):
    """Compact visual item card returned inside AI chat replies."""

    menu_item_id: str
    name: str
    category_name: Optional[str] = None
    price: float = Field(..., ge=0)
    sale_percent: float = 0.0
    effective_price: float = Field(..., ge=0)
    image_url: Optional[str] = None
    is_available: bool = True
    stock_quantity: int = 0
    has_spice_level: bool = False
    addon_summary: Optional[str] = None


class SuggestedDealCard(BaseModel):
    """Compact visual combo deal card returned inside AI chat replies."""

    deal_id: str
    title: str
    description: Optional[str] = None
    image_url: Optional[str] = None
    original_price: float = Field(..., ge=0)
    deal_price: float = Field(..., ge=0)
    savings_percent: float = 0.0
    items: list[dict[str, Any]] = Field(default_factory=list)


class AgentChatResponse(BaseModel):
    """Response returned by POST /api/v1/agent/chat."""

    session_id: str
    reply: str
    draft: Optional[OrderDraft] = None
    tools_used: list[ToolExecutionRecord] = Field(default_factory=list)
    suggested_items: list[SuggestedMenuItemCard] = Field(default_factory=list)
    suggested_deals: list[SuggestedDealCard] = Field(default_factory=list)
    awaiting_confirmation: bool = False


class AgentSessionResponse(BaseModel):
    """Persisted session history and active draft."""

    session_id: str
    messages: list[AgentMessageEntry] = Field(default_factory=list)
    active_draft: Optional[OrderDraft] = None
    updated_at: datetime


class AgentConfirmDraftResponse(BaseModel):
    """Response returned after explicit draft confirmation creates a real order."""

    session_id: str
    draft_id: str
    order: OrderResponse
    message: str


# ---------------------------------------------------------------------------
# Strict Tool Argument Validation Schemas
# ---------------------------------------------------------------------------

class GetMenuArgs(BaseModel):
    model_config = ConfigDict(extra="forbid")

    search: Optional[str] = Field(default=None, max_length=100)
    category: Optional[str] = Field(default=None, max_length=100)
    available_only: bool = False
    max_price: Optional[float] = Field(default=None, ge=0)


class CheckStockArgs(BaseModel):
    model_config = ConfigDict(extra="forbid")

    item_id: str = Field(..., min_length=1, max_length=64)
    quantity: int = Field(default=1, ge=1, le=100)


class BillItemArg(BaseModel):
    model_config = ConfigDict(extra="forbid")

    item_id: str = Field(..., min_length=1, max_length=64)
    quantity: int = Field(..., ge=1, le=100)
    notes: Optional[str] = Field(default=None, max_length=200)


class CalculateBillArgs(BaseModel):
    model_config = ConfigDict(extra="forbid")

    items: list[BillItemArg] = Field(..., min_length=1, max_length=30)
    budget: Optional[float] = Field(default=None, ge=0)
    voucher_code: Optional[str] = Field(default=None, max_length=32)
    order_type: Optional[OrderType] = None
    table_number: Optional[str] = Field(default=None, max_length=20)
    order_notes: Optional[str] = Field(default=None, max_length=400)


class CreateOrderArgs(BaseModel):
    model_config = ConfigDict(extra="forbid")

    items: list[BillItemArg] = Field(..., min_length=1, max_length=30)
    customer_id: Optional[str] = Field(default=None, max_length=64)


class GetOrderStatusArgs(BaseModel):
    model_config = ConfigDict(extra="forbid")

    order_id: str = Field(..., min_length=1, max_length=80)


class GetAvailableVouchersArgs(BaseModel):
    model_config = ConfigDict(extra="forbid")


class GetActiveDealsArgs(BaseModel):
    model_config = ConfigDict(extra="forbid")


class GetSalesReportArgs(BaseModel):
    model_config = ConfigDict(extra="forbid")

    period: Literal["daily", "monthly", "total", "best_selling"] = "total"
    limit_or_window: int = Field(default=7, ge=1, le=30)


class UpdateOrderStatusArgs(BaseModel):
    model_config = ConfigDict(extra="forbid")

    order_id: str = Field(..., min_length=1, max_length=80)
    status: OrderStatus
