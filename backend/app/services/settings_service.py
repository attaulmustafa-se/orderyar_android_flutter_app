"""Restaurant settings and simulated SaaS subscription service."""

from typing import Any

from pymongo.database import Database

from app.core.config import settings as app_settings
from app.models.settings import (
    RestaurantSettingsResponse,
    RestaurantSettingsUpdateRequest,
    SubscriptionPlanInfo,
    SubscriptionResponse,
    SubscriptionUpdateRequest,
)
from app.repositories import subscription_repo
from app.utils.constants import (
    DEFAULT_CURRENCY,
    SUBSCRIPTION_PLANS,
    SubscriptionStatus,
    SubscriptionTier,
)


def to_subscription_response(doc: dict[str, Any]) -> SubscriptionResponse:
    tier = SubscriptionTier(doc["plan_tier"])
    plan_meta = SUBSCRIPTION_PLANS[tier]
    return SubscriptionResponse(
        id=str(doc["_id"]),
        restaurant_key=doc["restaurant_key"],
        restaurant_name=doc["restaurant_name"],
        plan_tier=tier,
        monthly_price_pkr=float(plan_meta["monthly_price_pkr"]),
        currency=doc.get("currency", DEFAULT_CURRENCY),
        status=SubscriptionStatus(doc["status"]),
        is_simulated=bool(doc.get("is_simulated", True)),
        trial_started_at=doc.get("trial_started_at"),
        trial_ends_at=doc.get("trial_ends_at"),
        features={k: bool(v) for k, v in (doc.get("features") or {}).items()},
        updated_by=str(doc["updated_by"]) if doc.get("updated_by") else None,
        created_at=doc["created_at"],
        updated_at=doc["updated_at"],
    )


def list_subscription_plans() -> list[SubscriptionPlanInfo]:
    return [
        SubscriptionPlanInfo(
            plan_tier=tier,
            monthly_price_pkr=float(meta["monthly_price_pkr"]),
            currency=DEFAULT_CURRENCY,
            features={k: bool(v) for k, v in meta["features"].items()},  # type: ignore[union-attr]
        )
        for tier, meta in SUBSCRIPTION_PLANS.items()
    ]


def get_current_subscription(db: Database | None = None) -> SubscriptionResponse:
    doc = subscription_repo.get_subscription(db=db)
    if doc is None:
        doc = subscription_repo.upsert_subscription(
            plan_tier=SubscriptionTier.STANDARD,
            status=SubscriptionStatus.TRIAL,
            trial_days=14,
            db=db,
        )
    return to_subscription_response(doc)


def update_subscription(
    payload: SubscriptionUpdateRequest,
    admin_user: dict[str, Any],
    db: Database | None = None,
) -> SubscriptionResponse:
    existing = subscription_repo.get_subscription(db=db)
    doc = subscription_repo.upsert_subscription(
        restaurant_name=existing["restaurant_name"] if existing else app_settings.app_name,
        plan_tier=payload.plan_tier,
        status=payload.status,
        trial_days=payload.trial_days,
        updated_by=admin_user["_id"],
        db=db,
    )
    return to_subscription_response(doc)


def get_restaurant_settings(db: Database | None = None) -> RestaurantSettingsResponse:
    sub = get_current_subscription(db=db)
    return RestaurantSettingsResponse(
        restaurant_key=sub.restaurant_key,
        restaurant_name=sub.restaurant_name,
        currency=app_settings.default_currency,
        tax_rate=float(app_settings.default_tax_rate),
        plan_tier=sub.plan_tier,
        status=sub.status,
        is_simulated=sub.is_simulated,
        updated_at=sub.updated_at,
    )


def update_restaurant_settings(
    payload: RestaurantSettingsUpdateRequest,
    admin_user: dict[str, Any],
    db: Database | None = None,
) -> RestaurantSettingsResponse:
    current = get_current_subscription(db=db)
    doc = subscription_repo.upsert_subscription(
        restaurant_key=current.restaurant_key,
        restaurant_name=payload.restaurant_name.strip(),
        plan_tier=current.plan_tier,
        status=current.status,
        updated_by=admin_user["_id"],
        db=db,
    )
    sub = to_subscription_response(doc)
    return RestaurantSettingsResponse(
        restaurant_key=sub.restaurant_key,
        restaurant_name=sub.restaurant_name,
        currency=app_settings.default_currency,
        tax_rate=float(app_settings.default_tax_rate),
        plan_tier=sub.plan_tier,
        status=sub.status,
        is_simulated=sub.is_simulated,
        updated_at=sub.updated_at,
    )
