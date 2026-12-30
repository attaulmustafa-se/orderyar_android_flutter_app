"""PyMongo repository for the `subscriptions` collection (simulated SaaS plans)."""

from datetime import timedelta
from typing import Any

from bson import ObjectId
from pymongo import ReturnDocument
from pymongo.collection import Collection
from pymongo.database import Database

from app.core.database import get_database
from app.utils.constants import (
    CollectionName,
    DEFAULT_CURRENCY,
    DEFAULT_RESTAURANT_KEY,
    DEFAULT_RESTAURANT_NAME,
    SUBSCRIPTION_PLANS,
    SubscriptionStatus,
    SubscriptionTier,
)
from app.utils.helpers import to_object_id, utc_now


def _col(db: Database | None = None) -> Collection[dict[str, Any]]:
    return (db if db is not None else get_database())[CollectionName.SUBSCRIPTIONS.value]


def upsert_subscription(
    *,
    restaurant_key: str = DEFAULT_RESTAURANT_KEY,
    restaurant_name: str = DEFAULT_RESTAURANT_NAME,
    plan_tier: SubscriptionTier = SubscriptionTier.STANDARD,
    status: SubscriptionStatus = SubscriptionStatus.TRIAL,
    trial_days: int = 14,
    updated_by: str | ObjectId | None = None,
    db: Database | None = None,
) -> dict[str, Any]:
    """Create or update the single restaurant's simulated subscription document."""
    now = utc_now()
    plan_meta = SUBSCRIPTION_PLANS[plan_tier]
    trial_started_at = now if status == SubscriptionStatus.TRIAL else None
    trial_ends_at = now + timedelta(days=trial_days) if status == SubscriptionStatus.TRIAL else None

    doc = _col(db).find_one_and_update(
        {"restaurant_key": restaurant_key},
        {
            "$set": {
                "restaurant_name": restaurant_name,
                "plan_tier": plan_tier.value,
                "monthly_price_pkr": float(plan_meta["monthly_price_pkr"]),
                "currency": DEFAULT_CURRENCY,
                "status": status.value,
                "is_simulated": True,
                "trial_started_at": trial_started_at,
                "trial_ends_at": trial_ends_at,
                "features": plan_meta["features"],
                "updated_by": to_object_id(updated_by, "updated_by") if updated_by else None,
                "updated_at": now,
            },
            "$setOnInsert": {
                "restaurant_key": restaurant_key,
                "created_at": now,
            },
        },
        upsert=True,
        return_document=ReturnDocument.AFTER,
    )
    assert doc is not None
    return doc


def get_subscription(
    restaurant_key: str = DEFAULT_RESTAURANT_KEY,
    db: Database | None = None,
) -> dict[str, Any] | None:
    return _col(db).find_one({"restaurant_key": restaurant_key})
