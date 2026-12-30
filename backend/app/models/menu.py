"""Pydantic models for the `menu_items` collection."""

from datetime import datetime
from typing import Literal, Optional

from pydantic import BaseModel, Field

from app.utils.constants import DEFAULT_CURRENCY


class AddonOption(BaseModel):
    """Admin-configurable add-on choice (e.g. Extra Cheese +Rs. 150, Mint Chutney +Rs. 60)."""

    name: str = Field(..., min_length=1, max_length=80)
    extra_price: float = Field(default=0.0, ge=0, description="Additional charge in PKR.")


class AddonGroup(BaseModel):
    """Admin-configurable add-on group (checklist or single choice) attached to a dish."""

    name: str = Field(..., min_length=1, max_length=80)
    selection_type: Literal["single", "multi"] = "multi"
    options: list[AddonOption] = Field(default_factory=list, max_length=25)


class MenuItemBase(BaseModel):
    """Shared menu item fields (all prices sourced from MongoDB)."""

    name: str = Field(..., min_length=1, max_length=120)
    description: str = Field(..., min_length=1, max_length=500)
    category_id: str = Field(..., description="ObjectId reference to `categories` collection.")
    price: float = Field(..., ge=0, description="Unit price in PKR.")
    currency: str = Field(default=DEFAULT_CURRENCY, max_length=10)
    is_available: bool = True
    image_url: str = Field(..., min_length=1, max_length=500)
    image_id: Optional[str] = Field(default=None, max_length=64)
    ar_enabled: bool = False
    model_3d_url: Optional[str] = Field(default=None, max_length=500)
    model_3d_id: Optional[str] = Field(default=None, max_length=64)
    sale_percent: float = Field(default=0.0, ge=0, le=90, description="Percentage discount (0-90).")
    has_spice_level: bool = False
    addon_groups: list[AddonGroup] = Field(default_factory=list, max_length=10)
    tags: list[str] = Field(default_factory=list)
    prep_time_minutes: int = Field(default=15, ge=0)


class MenuItemCreate(MenuItemBase):
    """Input schema for adding a menu item (also initializes its inventory record)."""

    initial_stock: int = Field(default=0, ge=0)
    low_stock_threshold: int = Field(default=5, ge=0)
    unit: str = Field(default="serving", min_length=1, max_length=30)


class MenuItemUpdate(BaseModel):
    """Partial update schema for modifying a menu item."""

    name: Optional[str] = Field(default=None, min_length=1, max_length=120)
    description: Optional[str] = Field(default=None, min_length=1, max_length=500)
    category_id: Optional[str] = None
    price: Optional[float] = Field(default=None, ge=0)
    is_available: Optional[bool] = None
    image_url: Optional[str] = Field(default=None, min_length=1, max_length=500)
    image_id: Optional[str] = Field(default=None, max_length=64)
    ar_enabled: Optional[bool] = None
    model_3d_url: Optional[str] = Field(default=None, max_length=500)
    model_3d_id: Optional[str] = Field(default=None, max_length=64)
    sale_percent: Optional[float] = Field(default=None, ge=0, le=90)
    has_spice_level: Optional[bool] = None
    addon_groups: Optional[list[AddonGroup]] = Field(default=None, max_length=10)
    tags: Optional[list[str]] = None
    prep_time_minutes: Optional[int] = Field(default=None, ge=0)


class AvailabilityToggleRequest(BaseModel):
    """Optional explicit availability value; omit to flip the current status."""

    is_available: Optional[bool] = None


class BulkSaleRequest(BaseModel):
    """Apply or clear a percentage sale across one or multiple menu items."""

    menu_item_ids: list[str] = Field(..., min_length=1, max_length=200)
    sale_percent: float = Field(..., ge=0, le=90)


class MenuItemResponse(MenuItemBase):
    """Serialized menu item document."""

    id: str
    slug: str
    effective_price: Optional[float] = Field(default=None, ge=0)
    category_name: Optional[str] = None
    stock_quantity: Optional[int] = Field(default=None, ge=0)
    low_stock_threshold: Optional[int] = Field(default=None, ge=0)
    created_at: datetime
    updated_at: datetime
