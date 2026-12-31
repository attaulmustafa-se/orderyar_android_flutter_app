"""Pydantic models for the `categories` collection."""

from datetime import datetime
from typing import Optional

from pydantic import BaseModel, Field


class CategoryBase(BaseModel):
    """Shared category fields."""

    name: str = Field(..., min_length=1, max_length=100)
    description: Optional[str] = Field(default=None, max_length=300)
    image_url: Optional[str] = Field(default=None, max_length=600)
    display_order: int = Field(default=0, ge=0)
    is_active: bool = True


class CategoryCreate(CategoryBase):
    """Input schema for creating a category."""


class CategoryUpdate(BaseModel):
    """Partial update schema for modifying a category."""

    name: Optional[str] = Field(default=None, min_length=1, max_length=100)
    description: Optional[str] = Field(default=None, max_length=300)
    image_url: Optional[str] = Field(default=None, max_length=600)
    display_order: Optional[int] = Field(default=None, ge=0)
    is_active: Optional[bool] = None


class CategoryResponse(CategoryBase):
    """Serialized category document."""

    id: str
    slug: str
    created_at: datetime
    updated_at: datetime
