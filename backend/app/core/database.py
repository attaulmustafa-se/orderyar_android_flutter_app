"""MongoDB connection manager, schema validators, and index initialization.

NOTE: Because PyMongo is synchronous, FastAPI route handlers that interact
with MongoDB should be defined with `def` (not `async def`) so FastAPI runs
them inside its threadpool without blocking the event loop.
"""

from typing import Any, Optional

from pymongo import ASCENDING, DESCENDING, TEXT, MongoClient
from pymongo.database import Database
from pymongo.errors import PyMongoError

from app.core.config import settings
from app.utils.constants import (
    CancellationRequestStatus,
    CollectionName,
    LanguageCode,
    OrderSource,
    OrderStatus,
    OrderType,
    PaymentStatus,
    SubscriptionStatus,
    SubscriptionTier,
    UserRole,
    VoucherType,
)


class MongoManager:
    """Holds the shared PyMongo client and database references."""

    client: Optional[MongoClient] = None
    db: Optional[Database] = None


mongo_manager = MongoManager()


# ---------------------------------------------------------------------------
# MongoDB $jsonSchema Validators (defense-in-depth at the database level)
# ---------------------------------------------------------------------------

COLLECTION_VALIDATORS: dict[str, dict[str, Any]] = {
    CollectionName.USERS.value: {
        "$jsonSchema": {
            "bsonType": "object",
            "required": ["name", "email", "password_hash", "role", "is_active", "created_at", "updated_at"],
            "properties": {
                "name": {"bsonType": "string", "minLength": 1},
                "email": {"bsonType": "string", "minLength": 3},
                "phone": {"bsonType": ["string", "null"]},
                "password_hash": {"bsonType": "string", "minLength": 10},
                "role": {"enum": [r.value for r in UserRole]},
                "preferred_language": {"enum": [l.value for l in LanguageCode]},
                "is_active": {"bsonType": "bool"},
                "created_at": {"bsonType": "date"},
                "updated_at": {"bsonType": "date"},
            },
        }
    },
    CollectionName.CATEGORIES.value: {
        "$jsonSchema": {
            "bsonType": "object",
            "required": ["name", "slug", "display_order", "is_active", "created_at", "updated_at"],
            "properties": {
                "name": {"bsonType": "string", "minLength": 1},
                "slug": {"bsonType": "string", "minLength": 1},
                "description": {"bsonType": ["string", "null"]},
                "image_url": {"bsonType": ["string", "null"]},
                "display_order": {"bsonType": ["int", "long"], "minimum": 0},
                "is_active": {"bsonType": "bool"},
                "created_at": {"bsonType": "date"},
                "updated_at": {"bsonType": "date"},
            },
        }
    },
    CollectionName.MENU_ITEMS.value: {
        "$jsonSchema": {
            "bsonType": "object",
            "required": [
                "name",
                "slug",
                "description",
                "category_id",
                "price",
                "currency",
                "is_available",
                "image_url",
                "created_at",
                "updated_at",
            ],
            "properties": {
                "name": {"bsonType": "string", "minLength": 1},
                "slug": {"bsonType": "string", "minLength": 1},
                "description": {"bsonType": "string", "minLength": 1},
                "category_id": {"bsonType": "objectId"},
                "price": {"bsonType": ["int", "long", "double", "decimal"], "minimum": 0},
                "currency": {"bsonType": "string"},
                "is_available": {"bsonType": "bool"},
                "image_url": {"bsonType": "string"},
                "image_id": {"bsonType": ["objectId", "null"]},
                "ar_enabled": {"bsonType": "bool"},
                "model_3d_url": {"bsonType": ["string", "null"]},
                "model_3d_id": {"bsonType": ["objectId", "null"]},
                "sale_percent": {"bsonType": ["int", "long", "double", "decimal"], "minimum": 0, "maximum": 90},
                "has_spice_level": {"bsonType": "bool"},
                "addon_groups": {"bsonType": "array"},
                "tags": {"bsonType": "array", "items": {"bsonType": "string"}},
                "prep_time_minutes": {"bsonType": ["int", "long"], "minimum": 0},
                "created_at": {"bsonType": "date"},
                "updated_at": {"bsonType": "date"},
            },
        }
    },
    CollectionName.INVENTORY.value: {
        "$jsonSchema": {
            "bsonType": "object",
            "required": [
                "menu_item_id",
                "stock_quantity",
                "low_stock_threshold",
                "unit",
                "updated_at",
                "created_at",
            ],
            "properties": {
                "menu_item_id": {"bsonType": "objectId"},
                "stock_quantity": {
                    "bsonType": ["int", "long"],
                    "minimum": 0,
                    "description": "Stock quantity must never be negative.",
                },
                "low_stock_threshold": {
                    "bsonType": ["int", "long"],
                    "minimum": 0,
                },
                "unit": {"bsonType": "string", "minLength": 1},
                "last_restocked_at": {"bsonType": ["date", "null"]},
                "created_at": {"bsonType": "date"},
                "updated_at": {"bsonType": "date"},
            },
        }
    },
    CollectionName.ORDERS.value: {
        "$jsonSchema": {
            "bsonType": "object",
            "required": [
                "order_number",
                "customer",
                "items",
                "subtotal",
                "tax_rate",
                "tax_amount",
                "total",
                "currency",
                "payment_status",
                "status",
                "source",
                "created_at",
                "updated_at",
            ],
            "properties": {
                "order_number": {"bsonType": "string", "minLength": 1},
                "customer_id": {"bsonType": ["objectId", "null"]},
                "customer": {
                    "bsonType": "object",
                    "required": ["name"],
                    "properties": {
                        "name": {"bsonType": "string", "minLength": 1},
                        "email": {"bsonType": ["string", "null"]},
                        "phone": {"bsonType": ["string", "null"]},
                    },
                },
                "items": {
                    "bsonType": "array",
                    "minItems": 1,
                    "items": {
                        "bsonType": "object",
                        "required": ["menu_item_id", "name", "unit_price", "quantity", "line_total"],
                        "properties": {
                            "menu_item_id": {"bsonType": "objectId"},
                            "name": {"bsonType": "string"},
                            "unit_price": {"bsonType": ["int", "long", "double", "decimal"], "minimum": 0},
                            "quantity": {"bsonType": ["int", "long"], "minimum": 1},
                            "line_total": {"bsonType": ["int", "long", "double", "decimal"], "minimum": 0},
                            "notes": {"bsonType": ["string", "null"]},
                        },
                    },
                },
                "subtotal": {"bsonType": ["int", "long", "double", "decimal"], "minimum": 0},
                "delivery_fee": {"bsonType": ["int", "long", "double", "decimal"], "minimum": 0},
                "tax_rate": {"bsonType": ["int", "long", "double", "decimal"], "minimum": 0},
                "tax_amount": {"bsonType": ["int", "long", "double", "decimal"], "minimum": 0},
                "discount_amount": {"bsonType": ["int", "long", "double", "decimal"], "minimum": 0},
                "voucher_code": {"bsonType": ["string", "null"]},
                "voucher_id": {"bsonType": ["objectId", "null"]},
                "total": {"bsonType": ["int", "long", "double", "decimal"], "minimum": 0},
                "currency": {"bsonType": "string"},
                "payment_status": {"enum": [p.value for p in PaymentStatus]},
                "status": {"enum": [s.value for s in OrderStatus]},
                "source": {"enum": [src.value for src in OrderSource]},
                "order_type": {"enum": [t.value for t in OrderType]},
                "table_number": {"bsonType": ["string", "null"]},
                "qr_token": {"bsonType": ["string", "null"]},
                "cancellation_status": {"enum": [c.value for c in CancellationRequestStatus]},
                "stock_restored": {"bsonType": "bool"},
                "notes": {"bsonType": ["string", "null"]},
                "status_history": {"bsonType": "array"},
                "created_at": {"bsonType": "date"},
                "updated_at": {"bsonType": "date"},
            },
        }
    },
    CollectionName.SUBSCRIPTIONS.value: {
        "$jsonSchema": {
            "bsonType": "object",
            "required": [
                "restaurant_key",
                "restaurant_name",
                "plan_tier",
                "monthly_price_pkr",
                "currency",
                "status",
                "is_simulated",
                "features",
                "created_at",
                "updated_at",
            ],
            "properties": {
                "restaurant_key": {"bsonType": "string", "minLength": 1},
                "restaurant_name": {"bsonType": "string", "minLength": 1},
                "plan_tier": {"enum": [t.value for t in SubscriptionTier]},
                "monthly_price_pkr": {"bsonType": ["int", "long", "double", "decimal"], "minimum": 0},
                "currency": {"bsonType": "string"},
                "status": {"enum": [s.value for s in SubscriptionStatus]},
                "is_simulated": {"bsonType": "bool"},
                "trial_started_at": {"bsonType": ["date", "null"]},
                "trial_ends_at": {"bsonType": ["date", "null"]},
                "features": {"bsonType": "object"},
                "updated_by": {"bsonType": ["objectId", "null"]},
                "created_at": {"bsonType": "date"},
                "updated_at": {"bsonType": "date"},
            },
        }
    },
    CollectionName.CANCELLATION_REQUESTS.value: {
        "$jsonSchema": {
            "bsonType": "object",
            "required": [
                "order_id",
                "order_number",
                "customer_id",
                "customer_name",
                "order_amount",
                "order_status_at_request",
                "reason",
                "status",
                "stock_restored",
                "created_at",
                "updated_at",
            ],
            "properties": {
                "order_id": {"bsonType": "objectId"},
                "order_number": {"bsonType": "string", "minLength": 1},
                "customer_id": {"bsonType": "objectId"},
                "customer_name": {"bsonType": "string", "minLength": 1},
                "customer_email": {"bsonType": ["string", "null"]},
                "order_amount": {"bsonType": ["int", "long", "double", "decimal"], "minimum": 0},
                "currency": {"bsonType": "string"},
                "order_status_at_request": {"enum": [s.value for s in OrderStatus]},
                "reason": {"bsonType": "string", "minLength": 1},
                "custom_reason": {"bsonType": ["string", "null"]},
                "status": {"enum": [c.value for c in CancellationRequestStatus]},
                "admin_note": {"bsonType": ["string", "null"]},
                "reviewed_by_id": {"bsonType": ["objectId", "null"]},
                "reviewed_by_name": {"bsonType": ["string", "null"]},
                "reviewed_at": {"bsonType": ["date", "null"]},
                "stock_restored": {"bsonType": "bool"},
                "created_at": {"bsonType": "date"},
                "updated_at": {"bsonType": "date"},
            },
        }
    },
    CollectionName.VOUCHERS.value: {
        "$jsonSchema": {
            "bsonType": "object",
            "required": [
                "code",
                "description",
                "discount_type",
                "discount_value",
                "min_order_amount",
                "per_customer_limit",
                "used_count",
                "is_active",
                "created_at",
                "updated_at",
            ],
            "properties": {
                "code": {"bsonType": "string", "minLength": 3},
                "description": {"bsonType": "string", "minLength": 1},
                "discount_type": {"enum": [v.value for v in VoucherType]},
                "discount_value": {"bsonType": ["int", "long", "double", "decimal"], "minimum": 0},
                "min_order_amount": {"bsonType": ["int", "long", "double", "decimal"], "minimum": 0},
                "max_discount": {"bsonType": ["int", "long", "double", "decimal", "null"]},
                "start_date": {"bsonType": ["date", "null"]},
                "expiry_date": {"bsonType": ["date", "null"]},
                "total_usage_limit": {"bsonType": ["int", "long", "null"]},
                "per_customer_limit": {"bsonType": ["int", "long"], "minimum": 1},
                "used_count": {"bsonType": ["int", "long"], "minimum": 0},
                "is_active": {"bsonType": "bool"},
                "created_at": {"bsonType": "date"},
                "updated_at": {"bsonType": "date"},
            },
        }
    },
    CollectionName.VOUCHER_REDEMPTIONS.value: {
        "$jsonSchema": {
            "bsonType": "object",
            "required": ["voucher_id", "voucher_code", "customer_id", "discount_amount", "created_at"],
            "properties": {
                "voucher_id": {"bsonType": "objectId"},
                "voucher_code": {"bsonType": "string", "minLength": 1},
                "customer_id": {"bsonType": "objectId"},
                "order_id": {"bsonType": ["objectId", "null"]},
                "order_number": {"bsonType": ["string", "null"]},
                "discount_amount": {"bsonType": ["int", "long", "double", "decimal"], "minimum": 0},
                "created_at": {"bsonType": "date"},
            },
        }
    },
    CollectionName.QR_CODES.value: {
        "$jsonSchema": {
            "bsonType": "object",
            "required": [
                "token",
                "qr_type",
                "restaurant_key",
                "restaurant_name",
                "label",
                "is_active",
                "scan_count",
                "created_at",
                "updated_at",
            ],
            "properties": {
                "token": {"bsonType": "string", "minLength": 8},
                "qr_type": {"enum": ["restaurant", "table"]},
                "restaurant_key": {"bsonType": "string", "minLength": 1},
                "restaurant_name": {"bsonType": "string", "minLength": 1},
                "table_number": {"bsonType": ["string", "null"]},
                "label": {"bsonType": "string", "minLength": 1},
                "is_active": {"bsonType": "bool"},
                "scan_count": {"bsonType": ["int", "long"], "minimum": 0},
                "expires_at": {"bsonType": ["date", "null"]},
                "created_at": {"bsonType": "date"},
                "updated_at": {"bsonType": "date"},
            },
        }
    },
    CollectionName.UPLOADED_IMAGES.value: {
        "$jsonSchema": {
            "bsonType": "object",
            "required": [
                "filename",
                "original_filename",
                "mime_type",
                "size_bytes",
                "image_url",
                "storage_backend",
                "created_at",
            ],
            "properties": {
                "filename": {"bsonType": "string", "minLength": 1},
                "original_filename": {"bsonType": "string", "minLength": 1},
                "mime_type": {"bsonType": "string", "minLength": 1},
                "size_bytes": {"bsonType": ["int", "long"], "minimum": 1},
                "width": {"bsonType": ["int", "long", "null"]},
                "height": {"bsonType": ["int", "long", "null"]},
                "image_url": {"bsonType": "string", "minLength": 1},
                "storage_backend": {"bsonType": "string", "minLength": 1},
                "uploaded_by": {"bsonType": ["objectId", "null"]},
                "created_at": {"bsonType": "date"},
            },
        }
    },
    CollectionName.AUDIT_LOGS.value: {
        "$jsonSchema": {
            "bsonType": "object",
            "required": ["module", "action", "summary", "actor_name", "actor_role", "created_at"],
            "properties": {
                "module": {"bsonType": "string", "minLength": 1},
                "action": {"bsonType": "string", "minLength": 1},
                "summary": {"bsonType": "string", "minLength": 1},
                "entity_type": {"bsonType": ["string", "null"]},
                "entity_id": {"bsonType": ["string", "null"]},
                "actor_id": {"bsonType": ["objectId", "null"]},
                "actor_name": {"bsonType": "string", "minLength": 1},
                "actor_email": {"bsonType": ["string", "null"]},
                "actor_role": {"bsonType": "string", "minLength": 1},
                "details": {"bsonType": "object"},
                "created_at": {"bsonType": "date"},
            },
        }
    },
    CollectionName.FEEDBACK.value: {
        "$jsonSchema": {
            "bsonType": "object",
            "required": ["feedback_type", "customer_id", "customer_name", "rating", "created_at"],
            "properties": {
                "feedback_type": {"enum": ["order", "ai_chat"]},
                "customer_id": {"bsonType": "objectId"},
                "customer_name": {"bsonType": "string", "minLength": 1},
                "customer_email": {"bsonType": ["string", "null"]},
                "order_id": {"bsonType": ["objectId", "null"]},
                "order_number": {"bsonType": ["string", "null"]},
                "session_id": {"bsonType": ["string", "null"]},
                "message_snippet": {"bsonType": ["string", "null"]},
                "rating": {"bsonType": "int", "minimum": 1, "maximum": 5},
                "helpful": {"bsonType": ["bool", "null"]},
                "food_ratings": {"bsonType": "array"},
                "comment": {"bsonType": ["string", "null"]},
                "created_at": {"bsonType": "date"},
            },
        }
    },
    CollectionName.HERO_BANNERS.value: {
        "$jsonSchema": {
            "bsonType": "object",
            "required": [
                "image_url",
                "display_order",
                "hide_text_overlay",
                "is_active",
                "created_at",
                "updated_at",
            ],
            "properties": {
                "title": {"bsonType": ["string", "null"]},
                "subtitle": {"bsonType": ["string", "null"]},
                "badge_text": {"bsonType": ["string", "null"]},
                "cta_label": {"bsonType": ["string", "null"]},
                "image_url": {"bsonType": "string", "minLength": 1},
                "image_id": {"bsonType": ["objectId", "null"]},
                "target_route": {"bsonType": ["string", "null"]},
                "target_menu_item_id": {"bsonType": ["string", "null"]},
                "display_order": {"bsonType": ["int", "long"], "minimum": 0},
                "hide_text_overlay": {"bsonType": "bool"},
                "is_active": {"bsonType": "bool"},
                "created_at": {"bsonType": "date"},
                "updated_at": {"bsonType": "date"},
            },
        }
    },
    CollectionName.DEALS.value: {
        "$jsonSchema": {
            "bsonType": "object",
            "required": [
                "title",
                "items",
                "original_price",
                "deal_price",
                "is_active",
                "display_order",
                "created_at",
                "updated_at",
            ],
            "properties": {
                "title": {"bsonType": "string", "minLength": 1},
                "description": {"bsonType": "string"},
                "image_url": {"bsonType": ["string", "null"]},
                "items": {"bsonType": "array", "minItems": 1},
                "original_price": {"bsonType": ["int", "long", "double", "decimal"], "minimum": 0},
                "deal_price": {"bsonType": ["int", "long", "double", "decimal"], "minimum": 0},
                "is_active": {"bsonType": "bool"},
                "display_order": {"bsonType": ["int", "long"], "minimum": 0},
                "created_at": {"bsonType": "date"},
                "updated_at": {"bsonType": "date"},
            },
        }
    },
}


# ---------------------------------------------------------------------------
# Connection & Initialization Helpers
# ---------------------------------------------------------------------------

def connect_to_mongo() -> None:
    """Initialize the PyMongo client and select the target database."""
    if mongo_manager.client is None:
        mongo_manager.client = MongoClient(
            settings.mongo_uri,
            serverSelectionTimeoutMS=3000,
            tz_aware=True,
        )
        mongo_manager.db = mongo_manager.client[settings.mongo_db_name]


def close_mongo_connection() -> None:
    """Close the active PyMongo client cleanly."""
    if mongo_manager.client is not None:
        mongo_manager.client.close()
        mongo_manager.client = None
        mongo_manager.db = None


def get_database() -> Database:
    """Return the active MongoDB database instance."""
    if mongo_manager.db is None:
        connect_to_mongo()
    assert mongo_manager.db is not None
    return mongo_manager.db


def ping_mongo() -> bool:
    """Return True if MongoDB responds to a ping command."""
    try:
        client = mongo_manager.client
        if client is None:
            connect_to_mongo()
            client = mongo_manager.client
        if client is None:
            return False
        client.admin.command("ping")
        return True
    except PyMongoError:
        return False


def ensure_collections_and_validators(db: Database) -> None:
    """Create collections with strict $jsonSchema validators (idempotent)."""
    existing = set(db.list_collection_names())
    for name, validator in COLLECTION_VALIDATORS.items():
        if name not in existing:
            db.create_collection(
                name,
                validator=validator,
                validationLevel="strict",
                validationAction="error",
            )
        else:
            db.command(
                "collMod",
                name,
                validator=validator,
                validationLevel="strict",
                validationAction="error",
            )


def create_indexes(db: Database) -> None:
    """Create unique, lookup, sort, and text-search indexes (idempotent)."""
    # users
    users = db[CollectionName.USERS.value]
    users.create_index([("email", ASCENDING)], unique=True, name="uniq_users_email")
    users.create_index([("role", ASCENDING)], name="idx_users_role")

    # categories
    categories = db[CollectionName.CATEGORIES.value]
    categories.create_index([("slug", ASCENDING)], unique=True, name="uniq_categories_slug")
    categories.create_index([("name", ASCENDING)], unique=True, name="uniq_categories_name")
    categories.create_index([("display_order", ASCENDING)], name="idx_categories_display_order")

    # menu_items
    menu_items = db[CollectionName.MENU_ITEMS.value]
    menu_items.create_index([("slug", ASCENDING)], unique=True, name="uniq_menu_items_slug")
    menu_items.create_index([("category_id", ASCENDING)], name="idx_menu_items_category_id")
    menu_items.create_index(
        [("is_available", ASCENDING), ("price", ASCENDING)],
        name="idx_menu_items_available_price",
    )
    menu_items.create_index(
        [("name", TEXT), ("description", TEXT), ("tags", TEXT)],
        name="txt_menu_items_search",
    )

    # inventory
    inventory = db[CollectionName.INVENTORY.value]
    inventory.create_index(
        [("menu_item_id", ASCENDING)],
        unique=True,
        name="uniq_inventory_menu_item_id",
    )
    inventory.create_index([("stock_quantity", ASCENDING)], name="idx_inventory_stock_quantity")

    # orders
    orders = db[CollectionName.ORDERS.value]
    orders.create_index([("order_number", ASCENDING)], unique=True, name="uniq_orders_order_number")
    orders.create_index([("customer_id", ASCENDING)], name="idx_orders_customer_id")
    orders.create_index(
        [("status", ASCENDING), ("created_at", DESCENDING)],
        name="idx_orders_status_created_at",
    )
    orders.create_index([("created_at", DESCENDING)], name="idx_orders_created_at_desc")
    orders.create_index([("voucher_code", ASCENDING)], name="idx_orders_voucher_code")
    orders.create_index([("table_number", ASCENDING)], name="idx_orders_table_number")

    # subscriptions
    subscriptions = db[CollectionName.SUBSCRIPTIONS.value]
    subscriptions.create_index(
        [("restaurant_key", ASCENDING)],
        unique=True,
        name="uniq_subscriptions_restaurant_key",
    )
    subscriptions.create_index([("status", ASCENDING)], name="idx_subscriptions_status")

    # agent_sessions
    agent_sessions = db["agent_sessions"]
    agent_sessions.create_index(
        [("session_id", ASCENDING)],
        unique=True,
        name="uniq_agent_sessions_session_id",
    )
    agent_sessions.create_index([("user_id", ASCENDING)], name="idx_agent_sessions_user_id")

    # cancellation_requests
    cancellations = db[CollectionName.CANCELLATION_REQUESTS.value]
    cancellations.create_index([("order_id", ASCENDING)], name="idx_cancellations_order_id")
    cancellations.create_index([("customer_id", ASCENDING)], name="idx_cancellations_customer_id")
    cancellations.create_index(
        [("status", ASCENDING), ("created_at", DESCENDING)],
        name="idx_cancellations_status_created",
    )
    # Partial unique index ensures at most one pending request per order even under races
    cancellations.create_index(
        [("order_id", ASCENDING)],
        unique=True,
        partialFilterExpression={"status": CancellationRequestStatus.PENDING_APPROVAL.value},
        name="uniq_pending_cancellation_per_order",
    )

    # vouchers
    vouchers = db[CollectionName.VOUCHERS.value]
    vouchers.create_index([("code", ASCENDING)], unique=True, name="uniq_vouchers_code")
    vouchers.create_index([("is_active", ASCENDING), ("expiry_date", ASCENDING)], name="idx_vouchers_active_expiry")

    # voucher_redemptions
    redemptions = db[CollectionName.VOUCHER_REDEMPTIONS.value]
    redemptions.create_index(
        [("voucher_id", ASCENDING), ("customer_id", ASCENDING)],
        name="idx_redemptions_voucher_customer",
    )
    redemptions.create_index([("order_id", ASCENDING)], name="idx_redemptions_order_id")

    # qr_codes
    qr_codes = db[CollectionName.QR_CODES.value]
    qr_codes.create_index([("token", ASCENDING)], unique=True, name="uniq_qr_token")
    qr_codes.create_index([("is_active", ASCENDING), ("table_number", ASCENDING)], name="idx_qr_active_table")

    # uploaded_images
    uploads = db[CollectionName.UPLOADED_IMAGES.value]
    uploads.create_index([("filename", ASCENDING)], unique=True, name="uniq_uploaded_filename")

    # audit_logs
    audit_logs = db[CollectionName.AUDIT_LOGS.value]
    audit_logs.create_index([("created_at", DESCENDING)], name="idx_audit_created_at")
    audit_logs.create_index([("module", ASCENDING), ("created_at", DESCENDING)], name="idx_audit_module_created")
    audit_logs.create_index([("action", ASCENDING), ("created_at", DESCENDING)], name="idx_audit_action_created")

    # feedback
    feedback_col = db[CollectionName.FEEDBACK.value]
    feedback_col.create_index([("created_at", DESCENDING)], name="idx_feedback_created_at")
    feedback_col.create_index([("feedback_type", ASCENDING), ("created_at", DESCENDING)], name="idx_feedback_type_created")
    feedback_col.create_index([("customer_id", ASCENDING)], name="idx_feedback_customer")
    feedback_col.create_index(
        [("order_id", ASCENDING)],
        unique=True,
        partialFilterExpression={"feedback_type": "order"},
        name="uniq_feedback_per_order",
    )

    # hero_banners
    banners_col = db[CollectionName.HERO_BANNERS.value]
    banners_col.create_index(
        [("is_active", ASCENDING), ("display_order", ASCENDING)],
        name="idx_hero_banners_active_order",
    )

    # deals
    deals_col = db[CollectionName.DEALS.value]
    deals_col.create_index(
        [("is_active", ASCENDING), ("display_order", ASCENDING)],
        name="idx_deals_active_order",
    )

    # report_history
    rep_hist = db[CollectionName.REPORT_HISTORY.value]
    rep_hist.create_index([("created_at", DESCENDING)], name="idx_report_history_created")

    # admin_report_chats
    rep_chats = db[CollectionName.ADMIN_REPORT_CHATS.value]
    rep_chats.create_index([("session_id", ASCENDING)], name="idx_report_chats_session")

    # promo_videos
    pv_col = db[CollectionName.PROMO_VIDEOS.value]
    pv_col.create_index([("slot", ASCENDING)], unique=True, name="uniq_promo_video_slot")

    # notifications
    notif_col = db[CollectionName.NOTIFICATIONS.value]
    notif_col.create_index([("user_id", ASCENDING), ("created_at", DESCENDING)], name="idx_notif_user_created")
    notif_col.create_index([("user_id", ASCENDING), ("is_read", ASCENDING)], name="idx_notif_user_read")


def init_database(db: Database | None = None) -> None:
    """Ensure all Orderyar collections, validators, and indexes exist."""
    target_db = db if db is not None else get_database()
    ensure_collections_and_validators(target_db)
    create_indexes(target_db)
