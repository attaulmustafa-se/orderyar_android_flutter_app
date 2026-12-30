"""Pydantic models for the `subscriptions` collection (simulated SaaS plans)."""

from datetime import datetime
from typing import Optional

from pydantic import BaseModel, Field

from app.utils.constants import (
    DEFAULT_CURRENCY,
    SubscriptionStatus,
    SubscriptionTier,
)


class SubscriptionPlanInfo(BaseModel):
    """Static SaaS plan catalog metadata."""

    plan_tier: SubscriptionTier
    monthly_price_pkr: float = Field(..., ge=0)
    currency: str = DEFAULT_CURRENCY
    features: dict[str, bool] = Field(default_factory=dict)


class SubscriptionUpdateRequest(BaseModel):
    """Admin request to simulate activating or starting a trial for a plan."""

    plan_tier: SubscriptionTier
    status: SubscriptionStatus = SubscriptionStatus.ACTIVE
    trial_days: int = Field(default=14, ge=1, le=90)


class RestaurantSettingsResponse(BaseModel):
    """Single-restaurant operational settings persisted in MongoDB."""

    restaurant_key: str
    restaurant_name: str
    currency: str = DEFAULT_CURRENCY
    tax_rate: float = Field(default=0.0, ge=0)
    plan_tier: SubscriptionTier
    status: SubscriptionStatus
    is_simulated: bool = True
    updated_at: datetime


class RestaurantSettingsUpdateRequest(BaseModel):
    """Admin payload to update restaurant display name."""

    restaurant_name: str = Field(..., min_length=2, max_length=120)


class SubscriptionResponse(BaseModel):
    """Serialized simulated subscription record for the restaurant."""

    id: str
    restaurant_key: str
    restaurant_name: str
    plan_tier: SubscriptionTier
    monthly_price_pkr: float = Field(..., ge=0)
    currency: str = DEFAULT_CURRENCY
    status: SubscriptionStatus
    is_simulated: bool = True
    trial_started_at: Optional[datetime] = None
    trial_ends_at: Optional[datetime] = None
    features: dict[str, bool] = Field(default_factory=dict)
    updated_by: Optional[str] = None
    created_at: datetime
    updated_at: datetime
