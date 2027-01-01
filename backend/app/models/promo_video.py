"""Pydantic schemas for the single homepage promo video."""

from datetime import datetime
from typing import Optional

from pydantic import BaseModel, Field


class PromoVideoUpsert(BaseModel):
    """Admin payload to set/replace the single active homepage video."""

    title: str = Field(..., min_length=1, max_length=120)
    caption: Optional[str] = Field(default=None, max_length=240)
    video_url: str = Field(..., min_length=5, max_length=600)
    thumbnail_url: Optional[str] = Field(default=None, max_length=600)
    target_menu_item_id: Optional[str] = Field(default=None, max_length=64)
    is_active: bool = True


class PromoVideoResponse(BaseModel):
    """Public/admin response for the single homepage promo video."""

    id: str
    title: str
    caption: Optional[str] = None
    video_url: str
    thumbnail_url: Optional[str] = None
    target_menu_item_id: Optional[str] = None
    is_active: bool = True
    updated_at: datetime
