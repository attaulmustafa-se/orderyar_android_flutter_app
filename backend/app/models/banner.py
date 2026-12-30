"""Pydantic schemas for admin-managed home screen Hero Banners / Promotional Posters."""

from datetime import datetime
from typing import Optional

from pydantic import BaseModel, Field


class HeroBannerBase(BaseModel):
    """Shared fields for a promotional poster displayed on the Home Hero Banner."""

    title: Optional[str] = Field(default=None, max_length=120)
    subtitle: Optional[str] = Field(default=None, max_length=240)
    badge_text: Optional[str] = Field(default=None, max_length=40)
    cta_label: Optional[str] = Field(default=None, max_length=40)
    image_url: str = Field(..., min_length=1, max_length=600)
    image_id: Optional[str] = Field(default=None, max_length=64)
    target_route: Optional[str] = Field(default="/menu", max_length=120)
    target_menu_item_id: Optional[str] = Field(default=None, max_length=64)
    display_order: int = Field(default=0, ge=0, le=999)
    hide_text_overlay: bool = Field(
        default=False,
        description="Set True when the poster artwork already contains baked-in headlines/offers.",
    )
    is_active: bool = True


class HeroBannerCreate(HeroBannerBase):
    """Payload for adding a new hero banner poster."""


class HeroBannerUpdate(BaseModel):
    """Partial update payload for editing or reordering a hero banner."""

    title: Optional[str] = Field(default=None, max_length=120)
    subtitle: Optional[str] = Field(default=None, max_length=240)
    badge_text: Optional[str] = Field(default=None, max_length=40)
    cta_label: Optional[str] = Field(default=None, max_length=40)
    image_url: Optional[str] = Field(default=None, min_length=1, max_length=600)
    image_id: Optional[str] = Field(default=None, max_length=64)
    target_route: Optional[str] = Field(default=None, max_length=120)
    target_menu_item_id: Optional[str] = Field(default=None, max_length=64)
    display_order: Optional[int] = Field(default=None, ge=0, le=999)
    hide_text_overlay: Optional[bool] = None
    is_active: Optional[bool] = None


class HeroBannerResponse(HeroBannerBase):
    """Serialized hero banner returned to Admin Web and Flutter Customer App."""

    id: str
    created_at: datetime
    updated_at: datetime
