"""Pydantic models for the `users` collection."""

from datetime import datetime
from typing import Optional

from pydantic import BaseModel, Field

from app.utils.constants import LanguageCode, UserRole


class UserBase(BaseModel):
    """Shared user attributes."""

    name: str = Field(..., min_length=1, max_length=120)
    email: str = Field(..., min_length=3, max_length=255)
    phone: Optional[str] = Field(default=None, max_length=30)
    role: UserRole = UserRole.CUSTOMER
    preferred_language: LanguageCode = LanguageCode.EN
    is_active: bool = True


class LanguagePreferenceUpdate(BaseModel):
    """Customer language preference update payload."""

    preferred_language: LanguageCode


class ProfileUpdate(BaseModel):
    """Customer self-service profile update payload (never allows role escalation)."""

    name: Optional[str] = Field(default=None, min_length=1, max_length=120)
    phone: Optional[str] = Field(default=None, max_length=30)


class UserCreate(UserBase):
    """Input model for creating a new user account."""

    password: str = Field(..., min_length=6, max_length=128)


class UserDocument(UserBase):
    """Internal MongoDB representation (never return password_hash to clients)."""

    id: str
    password_hash: str
    created_at: datetime
    updated_at: datetime


class SavedAddress(BaseModel):
    """Customer saved delivery address (multiple addresses supported)."""

    id: str
    label: str = Field(..., min_length=1, max_length=40)
    address_text: str = Field(..., min_length=3, max_length=300)
    area_label: Optional[str] = Field(default=None, max_length=100)
    lat: Optional[float] = None
    lng: Optional[float] = None
    is_default: bool = False


class SavedAddressCreate(BaseModel):
    label: str = Field(..., min_length=1, max_length=40)
    address_text: str = Field(..., min_length=3, max_length=300)
    area_label: Optional[str] = Field(default=None, max_length=100)
    lat: Optional[float] = None
    lng: Optional[float] = None
    is_default: bool = False


class UserResponse(UserBase):
    """Public-safe user representation."""

    id: str
    favorite_item_ids: list[str] = Field(default_factory=list)
    saved_addresses: list[SavedAddress] = Field(default_factory=list)
    created_at: datetime
    updated_at: datetime
