"""Pydantic schemas for vouchers, discount validation, and redemptions."""

from datetime import datetime
from typing import Optional

from pydantic import BaseModel, Field, field_validator

from app.utils.constants import OrderType, VoucherType


class VoucherBase(BaseModel):
    """Shared voucher configuration fields."""

    code: str = Field(..., min_length=3, max_length=32)
    description: str = Field(..., min_length=2, max_length=240)
    discount_type: VoucherType
    discount_value: float = Field(..., ge=0)
    min_order_amount: float = Field(default=0.0, ge=0)
    max_discount: Optional[float] = Field(default=None, ge=0)
    start_date: Optional[datetime] = None
    expiry_date: Optional[datetime] = None
    total_usage_limit: Optional[int] = Field(default=None, ge=1)
    per_customer_limit: int = Field(default=1, ge=1, le=100)
    is_active: bool = True

    @field_validator("code")
    @classmethod
    def normalize_code(cls, value: str) -> str:
        cleaned = value.strip().upper()
        if not cleaned.replace("-", "").replace("_", "").isalnum():
            raise ValueError("Voucher code may only contain letters, numbers, '-' or '_'.")
        return cleaned


class VoucherCreate(VoucherBase):
    """Admin payload for creating a voucher."""


class VoucherUpdate(BaseModel):
    """Admin partial update payload for modifying a voucher."""

    description: Optional[str] = Field(default=None, min_length=2, max_length=240)
    discount_type: Optional[VoucherType] = None
    discount_value: Optional[float] = Field(default=None, ge=0)
    min_order_amount: Optional[float] = Field(default=None, ge=0)
    max_discount: Optional[float] = Field(default=None, ge=0)
    start_date: Optional[datetime] = None
    expiry_date: Optional[datetime] = None
    total_usage_limit: Optional[int] = Field(default=None, ge=1)
    per_customer_limit: Optional[int] = Field(default=None, ge=1, le=100)
    is_active: Optional[bool] = None


class VoucherResponse(BaseModel):
    """Serialized voucher record."""

    id: str
    code: str
    description: str
    discount_type: VoucherType
    discount_value: float = Field(..., ge=0)
    min_order_amount: float = Field(..., ge=0)
    max_discount: Optional[float] = None
    start_date: Optional[datetime] = None
    expiry_date: Optional[datetime] = None
    total_usage_limit: Optional[int] = None
    per_customer_limit: int = 1
    used_count: int = 0
    is_active: bool = True
    created_at: datetime
    updated_at: datetime


class VoucherValidateItem(BaseModel):
    menu_item_id: str
    quantity: int = Field(..., ge=1, le=100)


class VoucherValidateRequest(BaseModel):
    """Validate a voucher against live MongoDB prices for the current customer."""

    code: str = Field(..., min_length=1, max_length=32)
    items: list[VoucherValidateItem] = Field(..., min_length=1, max_length=30)
    order_type: OrderType = OrderType.TAKEAWAY


class VoucherValidationResponse(BaseModel):
    """Deterministic backend bill breakdown after applying a voucher."""

    valid: bool
    code: str
    discount_type: VoucherType
    description: str
    subtotal: float = Field(..., ge=0)
    delivery_fee: float = Field(..., ge=0)
    tax_rate: float = Field(..., ge=0)
    tax_amount: float = Field(..., ge=0)
    discount_amount: float = Field(..., ge=0)
    total: float = Field(..., ge=0)
    currency: str = "PKR"
    message: str
