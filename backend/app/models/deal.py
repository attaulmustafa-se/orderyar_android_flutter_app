"""Pydantic models for exclusive combo/bundle Deals created in Admin Web."""

from datetime import datetime
from typing import Optional

from pydantic import BaseModel, Field


class DealItemEntry(BaseModel):
    """One dish + quantity paired inside an exclusive deal."""

    menu_item_id: str
    name: Optional[str] = Field(default=None, max_length=120)
    quantity: int = Field(default=1, ge=1, le=50)


class DealBase(BaseModel):
    title: str = Field(..., min_length=1, max_length=120)
    description: str = Field(default="", max_length=400)
    image_url: Optional[str] = Field(default=None, max_length=600)
    items: list[DealItemEntry] = Field(..., min_length=1, max_length=20)
    deal_price: float = Field(..., ge=0, description="Discounted bundle price in PKR.")
    is_active: bool = True
    display_order: int = Field(default=0, ge=0, le=999)


class DealCreate(DealBase):
    """Payload to create an exclusive deal."""


class DealUpdate(BaseModel):
    title: Optional[str] = Field(default=None, min_length=1, max_length=120)
    description: Optional[str] = Field(default=None, max_length=400)
    image_url: Optional[str] = Field(default=None, max_length=600)
    items: Optional[list[DealItemEntry]] = Field(default=None, min_length=1, max_length=20)
    deal_price: Optional[float] = Field(default=None, ge=0)
    is_active: Optional[bool] = None
    display_order: Optional[int] = Field(default=None, ge=0, le=999)


class DealResponse(DealBase):
    id: str
    original_price: float = Field(..., ge=0)
    savings_amount: float = Field(default=0.0, ge=0)
    savings_percent: float = Field(default=0.0, ge=0)
    created_at: datetime
    updated_at: datetime
