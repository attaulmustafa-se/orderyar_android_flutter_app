"""Pydantic models for the `inventory` collection."""

from datetime import datetime
from typing import Optional

from pydantic import BaseModel, Field


class InventoryBase(BaseModel):
    """Shared inventory tracking fields."""

    menu_item_id: str = Field(..., description="Unique ObjectId reference to `menu_items`.")
    stock_quantity: int = Field(..., ge=0, description="Live stock count; never negative.")
    low_stock_threshold: int = Field(default=5, ge=0)
    unit: str = Field(default="serving", min_length=1, max_length=30)


class InventoryCreate(InventoryBase):
    """Input schema for creating an inventory record."""


class InventoryAdjust(BaseModel):
    """Input schema for updating stock quantity and optional threshold/unit."""

    stock_quantity: int = Field(..., ge=0, description="New non-negative stock count.")
    low_stock_threshold: Optional[int] = Field(default=None, ge=0)
    unit: Optional[str] = Field(default=None, min_length=1, max_length=30)


class StockCheckItem(BaseModel):
    """Single item requested for availability check."""

    menu_item_id: str
    quantity: int = Field(default=1, ge=1)


class StockCheckBatchRequest(BaseModel):
    """Batch request to verify stock availability for multiple items."""

    items: list[StockCheckItem] = Field(..., min_length=1)


class StockCheckResult(BaseModel):
    """Authoritative stock availability check result from MongoDB."""

    menu_item_id: str
    name: str
    requested_quantity: int
    available_stock: int
    is_menu_available: bool
    in_stock: bool
    unit_price: float


class InventoryResponse(InventoryBase):
    """Serialized inventory document enriched with menu item info."""

    id: str
    menu_item_name: Optional[str] = None
    menu_item_price: Optional[float] = None
    menu_item_is_available: Optional[bool] = None
    is_low_stock: bool = False
    is_out_of_stock: bool = False
    last_restocked_at: Optional[datetime] = None
    created_at: datetime
    updated_at: datetime
