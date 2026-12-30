"""Simulated SaaS subscription and restaurant settings REST routes (admin only)."""

from typing import Any

from fastapi import APIRouter, Depends, status
from pymongo.database import Database

from app.core.deps import get_db, require_admin
from app.models.settings import (
    RestaurantSettingsResponse,
    RestaurantSettingsUpdateRequest,
    SubscriptionPlanInfo,
    SubscriptionResponse,
    SubscriptionUpdateRequest,
)
from app.services import settings_service

router = APIRouter()


@router.get("/plans", response_model=list[SubscriptionPlanInfo], status_code=status.HTTP_200_OK)
def get_plans(_admin: dict[str, Any] = Depends(require_admin)) -> list[SubscriptionPlanInfo]:
    """Return available simulated B2B SaaS plans (admin only)."""
    return settings_service.list_subscription_plans()


@router.get("/subscription", response_model=SubscriptionResponse, status_code=status.HTTP_200_OK)
def get_subscription(
    _admin: dict[str, Any] = Depends(require_admin),
    db: Database = Depends(get_db),
) -> SubscriptionResponse:
    """Return the restaurant's current simulated subscription record (admin only)."""
    return settings_service.get_current_subscription(db=db)


@router.patch("/subscription", response_model=SubscriptionResponse, status_code=status.HTTP_200_OK)
def update_subscription(
    payload: SubscriptionUpdateRequest,
    admin_user: dict[str, Any] = Depends(require_admin),
    db: Database = Depends(get_db),
) -> SubscriptionResponse:
    """Simulate activating or starting a trial on a subscription plan (admin only)."""
    return settings_service.update_subscription(payload, admin_user=admin_user, db=db)


@router.get("/restaurant", response_model=RestaurantSettingsResponse, status_code=status.HTTP_200_OK)
def get_restaurant_settings(
    _admin: dict[str, Any] = Depends(require_admin),
    db: Database = Depends(get_db),
) -> RestaurantSettingsResponse:
    """Return single-restaurant settings persisted in MongoDB (admin only)."""
    return settings_service.get_restaurant_settings(db=db)


@router.patch("/restaurant", response_model=RestaurantSettingsResponse, status_code=status.HTTP_200_OK)
def update_restaurant_settings(
    payload: RestaurantSettingsUpdateRequest,
    admin_user: dict[str, Any] = Depends(require_admin),
    db: Database = Depends(get_db),
) -> RestaurantSettingsResponse:
    """Update restaurant display name in MongoDB (admin only)."""
    return settings_service.update_restaurant_settings(payload, admin_user=admin_user, db=db)
