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


class UserResponse(UserBase):
    """Public-safe user representation."""

    id: str
    created_at: datetime
    updated_at: datetime
