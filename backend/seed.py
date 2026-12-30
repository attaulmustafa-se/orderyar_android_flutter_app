"""Idempotent database initialization and Pakistani restaurant seed script.

Usage:
    cd backend
    .\\venv\\Scripts\\python.exe seed.py

All database configuration comes from environment variables / `.env`.
No database credentials or user passwords are hardcoded in this file.
"""

from __future__ import annotations

from datetime import datetime, timedelta, timezone
import secrets
from typing import Any

import bcrypt
from pymongo.database import Database

from app.core.config import settings
from app.core.database import close_mongo_connection, connect_to_mongo, get_database, init_database
from app.repositories import (
    category_repo,
    inventory_repo,
    menu_repo,
    order_repo,
    qr_repo,
    subscription_repo,
    user_repo,
    voucher_repo,
)
from app.utils.constants import (
    DEFAULT_RESTAURANT_KEY,
    DEFAULT_RESTAURANT_NAME,
    OrderSource,
    OrderStatus,
    PaymentStatus,
    SubscriptionStatus,
    SubscriptionTier,
    UserRole,
    VoucherType,
)
from app.utils.helpers import slugify

# ---------------------------------------------------------------------------
# Realistic Single-Restaurant Pakistani Menu Catalog (PKR)
# ---------------------------------------------------------------------------

CATEGORIES: list[dict[str, Any]] = [
    {
        "name": "BBQ & Grill",
        "description": "Charcoal-grilled Pakistani kebabs, tikkas, and smoky platters.",
        "display_order": 1,
    },
    {
        "name": "Karahi & Handi",
        "description": "Traditional wok-cooked curries and creamy boneless handis.",
        "display_order": 2,
    },
    {
        "name": "Biryani & Rice",
        "description": "Fragrant basmati rice dishes layered with slow-cooked spices.",
        "display_order": 3,
    },
    {
        "name": "Burgers & Fast Food",
        "description": "Crispy zingers, loaded fries, and quick student favorites.",
        "display_order": 4,
    },
    {
        "name": "Tandoor & Breads",
        "description": "Freshly baked naan and roti straight from the clay tandoor.",
        "display_order": 5,
    },
    {
        "name": "Beverages",
        "description": "Chilled refreshers, traditional lassi, and hot chai.",
        "display_order": 6,
    },
    {
        "name": "Desserts",
        "description": "Classic Pakistani sweets to finish your meal.",
        "display_order": 7,
    },
]

# stock_quantity & low_stock_threshold drive the `inventory` collection.
# Intentionally includes 1 out-of-stock item and 2 low-stock items for FYP demos.
MENU_ITEMS: list[dict[str, Any]] = [
    # BBQ & Grill
    {
        "name": "Chicken Tikka (Leg Piece)",
        "category": "BBQ & Grill",
        "description": "Charcoal-roasted leg quarter marinated in yogurt, red chili, and whole spices.",
        "price": 550.0,
        "is_available": True,
        "image_url": "https://images.unsplash.com/photo-1599487488170-d11ec9c172f0?w=600",
        "tags": ["bbq", "spicy", "bestseller", "high-protein"],
        "prep_time_minutes": 20,
        "stock_quantity": 25,
        "low_stock_threshold": 5,
        "unit": "piece",
    },
    {
        "name": "Chicken Malai Boti (6 pcs)",
        "category": "BBQ & Grill",
        "description": "Creamy, melt-in-mouth boneless chicken cubes grilled over live coals.",
        "price": 790.0,
        "is_available": True,
        "image_url": "https://images.unsplash.com/photo-1603360946369-dc9bb6258143?w=600",
        "tags": ["bbq", "mild", "creamy"],
        "prep_time_minutes": 20,
        "stock_quantity": 18,
        "low_stock_threshold": 5,
        "unit": "plate",
    },
    {
        "name": "Beef Seekh Kebab (4 pcs)",
        "category": "BBQ & Grill",
        "description": "Juicy minced beef skewers seasoned with green chilies, coriander, and cumin.",
        "price": 680.0,
        "is_available": True,
        "image_url": "https://images.unsplash.com/photo-1544025162-d76694265947?w=600",
        "tags": ["bbq", "spicy", "beef"],
        "prep_time_minutes": 18,
        "stock_quantity": 20,
        "low_stock_threshold": 5,
        "unit": "plate",
    },
    {
        "name": "Peshawari Chapli Kebab (2 pcs)",
        "category": "BBQ & Grill",
        "description": "Crispy pan-fried flat beef kebabs with pomegranate seeds and crushed coriander.",
        "price": 620.0,
        "is_available": True,
        "image_url": "https://images.unsplash.com/photo-1529042410759-befb1204b468?w=600",
        "tags": ["bbq", "traditional", "beef"],
        "prep_time_minutes": 18,
        "stock_quantity": 3,  # Intentionally low stock for alerts/AI checks
        "low_stock_threshold": 5,
        "unit": "plate",
    },
    # Karahi & Handi
    {
        "name": "Chicken Karahi (Half)",
        "category": "Karahi & Handi",
        "description": "Classic tomato, ginger, and green chili wok curry cooked with desi ghee.",
        "price": 1450.0,
        "is_available": True,
        "image_url": "https://images.unsplash.com/photo-1631452180519-c014fe946bc7?w=600",
        "tags": ["karahi", "spicy", "bestseller", "sharing"],
        "prep_time_minutes": 30,
        "stock_quantity": 12,
        "low_stock_threshold": 4,
        "unit": "half-karahi",
    },
    {
        "name": "Mutton Karahi (Half)",
        "category": "Karahi & Handi",
        "description": "Tender bone-in mutton simmered in fresh tomatoes, black pepper, and ginger.",
        "price": 2450.0,
        "is_available": False,  # Intentionally unavailable/out-of-stock for AI alternative demo
        "image_url": "https://images.unsplash.com/photo-1585937421612-70a008356fbe?w=600",
        "tags": ["karahi", "mutton", "premium"],
        "prep_time_minutes": 40,
        "stock_quantity": 0,
        "low_stock_threshold": 3,
        "unit": "half-karahi",
    },
    {
        "name": "Chicken Makhni Handi",
        "category": "Karahi & Handi",
        "description": "Velvety butter-and-cream boneless chicken handi finished with roasted kasuri methi.",
        "price": 1590.0,
        "is_available": True,
        "image_url": "https://images.unsplash.com/photo-1603894584373-5ac82b2ae398?w=600",
        "tags": ["handi", "mild", "creamy", "sharing"],
        "prep_time_minutes": 25,
        "stock_quantity": 10,
        "low_stock_threshold": 3,
        "unit": "handi",
    },
    # Biryani & Rice
    {
        "name": "Special Chicken Biryani",
        "category": "Biryani & Rice",
        "description": "Aromatic Sindhi-style spiced chicken layered with saffron basmati rice and potato.",
        "price": 480.0,
        "is_available": True,
        "image_url": "https://images.unsplash.com/photo-1563379091339-03b21ab4a4f8?w=600",
        "tags": ["rice", "spicy", "bestseller", "budget-friendly"],
        "prep_time_minutes": 10,
        "stock_quantity": 30,
        "low_stock_threshold": 8,
        "unit": "plate",
    },
    {
        "name": "Beef Yakhni Pulao",
        "category": "Biryani & Rice",
        "description": "Slow-simmered beef broth rice garnished with crispy fried onions and tender beef chunks.",
        "price": 560.0,
        "is_available": True,
        "image_url": "https://images.unsplash.com/photo-1589302168068-964664d93dc0?w=600",
        "tags": ["rice", "mild", "beef"],
        "prep_time_minutes": 12,
        "stock_quantity": 16,
        "low_stock_threshold": 5,
        "unit": "plate",
    },
    # Burgers & Fast Food
    {
        "name": "Crispy Zinger Burger",
        "category": "Burgers & Fast Food",
        "description": "Golden fried chicken fillet with lettuce, signature garlic mayo, and toasted bun.",
        "price": 520.0,
        "is_available": True,
        "image_url": "https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=600",
        "tags": ["burger", "crispy", "bestseller", "budget-friendly"],
        "prep_time_minutes": 12,
        "stock_quantity": 28,
        "low_stock_threshold": 6,
        "unit": "burger",
    },
    {
        "name": "Loaded Masala Fries",
        "category": "Burgers & Fast Food",
        "description": "Crispy crinkle fries topped with chaat masala, melted cheese sauce, and jalapenos.",
        "price": 390.0,
        "is_available": True,
        "image_url": "https://images.unsplash.com/photo-1573080496219-bb080dd4f877?w=600",
        "tags": ["fries", "veg", "snack", "budget-friendly"],
        "prep_time_minutes": 10,
        "stock_quantity": 35,
        "low_stock_threshold": 8,
        "unit": "box",
    },
    {
        "name": "Chicken Shawarma Platter",
        "category": "Burgers & Fast Food",
        "description": "Sliced grilled chicken with pita, garlic tahini dip, pickles, and fresh salad.",
        "price": 590.0,
        "is_available": True,
        "image_url": "https://images.unsplash.com/photo-1529006557810-274b9b2fc783?w=600",
        "tags": ["platter", "grilled", "popular"],
        "prep_time_minutes": 15,
        "stock_quantity": 15,
        "low_stock_threshold": 4,
        "unit": "platter",
    },
    # Tandoor & Breads
    {
        "name": "Garlic Naan",
        "category": "Tandoor & Breads",
        "description": "Soft clay-oven flatbread brushed with butter, roasted garlic, and fresh coriander.",
        "price": 120.0,
        "is_available": True,
        "image_url": "https://images.unsplash.com/photo-1601050690597-df0568f70950?w=600",
        "tags": ["bread", "veg", "budget-friendly"],
        "prep_time_minutes": 5,
        "stock_quantity": 60,
        "low_stock_threshold": 15,
        "unit": "piece",
    },
    {
        "name": "Roghni Naan",
        "category": "Tandoor & Breads",
        "description": "Fluffy sesame-topped tandoori naan lightly glazed with pure desi ghee.",
        "price": 110.0,
        "is_available": True,
        "image_url": "https://images.unsplash.com/photo-1565557623262-b51c2513a641?w=600",
        "tags": ["bread", "veg", "budget-friendly"],
        "prep_time_minutes": 5,
        "stock_quantity": 70,
        "low_stock_threshold": 15,
        "unit": "piece",
    },
    # Beverages
    {
        "name": "Mint Margarita",
        "category": "Beverages",
        "description": "Chilled blended lime, fresh mint leaves, black salt, and sparkling soda.",
        "price": 260.0,
        "is_available": True,
        "image_url": "https://images.unsplash.com/photo-1513558161293-cdaf765ed2fd?w=600",
        "tags": ["drink", "cold", "refreshing", "veg"],
        "prep_time_minutes": 5,
        "stock_quantity": 40,
        "low_stock_threshold": 10,
        "unit": "glass",
    },
    {
        "name": "Kashmiri Pink Chai",
        "category": "Beverages",
        "description": "Aromatic pink milk tea topped with crushed pistachios and almonds.",
        "price": 240.0,
        "is_available": True,
        "image_url": "https://images.unsplash.com/photo-1544787219-7f47ccb76574?w=600",
        "tags": ["drink", "hot", "traditional", "veg"],
        "prep_time_minutes": 8,
        "stock_quantity": 4,  # Intentionally low stock for alerts
        "low_stock_threshold": 5,
        "unit": "cup",
    },
    {
        "name": "Chilled Soft Drink (345ml)",
        "category": "Beverages",
        "description": "Refreshing carbonated beverage served ice cold.",
        "price": 130.0,
        "is_available": True,
        "image_url": "https://images.unsplash.com/photo-1581636625402-29b2a704ef13?w=600",
        "tags": ["drink", "cold", "budget-friendly"],
        "prep_time_minutes": 2,
        "stock_quantity": 50,
        "low_stock_threshold": 12,
        "unit": "bottle",
    },
    # Desserts
    {
        "name": "Hot Gulab Jamun (3 pcs)",
        "category": "Desserts",
        "description": "Soft milk-solid dumplings soaked in warm cardamom-and-rose sugar syrup.",
        "price": 320.0,
        "is_available": True,
        "image_url": "https://images.unsplash.com/photo-1589301760014-d929f3979dbc?w=600",
        "tags": ["dessert", "sweet", "veg", "traditional"],
        "prep_time_minutes": 5,
        "stock_quantity": 22,
        "low_stock_threshold": 6,
        "unit": "serving",
    },
]


def _hash_password(plain_password: str) -> str:
    return bcrypt.hashpw(plain_password.encode("utf-8"), bcrypt.gensalt()).decode("utf-8")


def _seed_users(db: Database) -> tuple[dict[str, Any], dict[str, Any]]:
    admin_email = settings.seed_admin_email.strip().lower() or "admin@orderyar.local"
    admin_doc = user_repo.get_user_by_email(admin_email, db=db)
    if admin_doc is None:
        raw_pw = settings.seed_admin_password or secrets.token_urlsafe(12)
        admin_doc = user_repo.create_user(
            name=settings.seed_admin_name,
            email=admin_email,
            phone="+92-300-0000001",
            password_hash=_hash_password(raw_pw),
            role=UserRole.ADMIN,
            db=db,
        )
        if not settings.seed_admin_password:
            print(f"[seed] Created admin '{admin_email}' with generated dev password: {raw_pw}")
        else:
            print(f"[seed] Created admin '{admin_email}' using SEED_ADMIN_PASSWORD from env.")

    customer_email = settings.seed_customer_email.strip().lower() or "customer@orderyar.local"
    customer_doc = user_repo.get_user_by_email(customer_email, db=db)
    if customer_doc is None:
        raw_pw = settings.seed_customer_password or secrets.token_urlsafe(12)
        customer_doc = user_repo.create_user(
            name=settings.seed_customer_name,
            email=customer_email,
            phone="+92-300-1234567",
            password_hash=_hash_password(raw_pw),
            role=UserRole.CUSTOMER,
            db=db,
        )
        if not settings.seed_customer_password:
            print(f"[seed] Created customer '{customer_email}' with generated dev password: {raw_pw}")
        else:
            print(f"[seed] Created customer '{customer_email}' using SEED_CUSTOMER_PASSWORD from env.")

    return admin_doc, customer_doc


def _seed_categories(db: Database) -> dict[str, Any]:
    category_map: dict[str, Any] = {}
    for entry in CATEGORIES:
        existing = category_repo.get_category_by_slug(slugify(entry["name"]), db=db)
        if existing is None:
            existing = category_repo.create_category(**entry, db=db)
        category_map[entry["name"]] = existing
    return category_map


def _seed_menu_and_inventory(db: Database, category_map: dict[str, Any]) -> dict[str, Any]:
    item_map: dict[str, Any] = {}
    for entry in MENU_ITEMS:
        slug = slugify(entry["name"])
        menu_doc = menu_repo.get_menu_item_by_slug(slug, db=db)
        if menu_doc is None:
            menu_doc = menu_repo.create_menu_item(
                name=entry["name"],
                description=entry["description"],
                category_id=category_map[entry["category"]]["_id"],
                price=entry["price"],
                is_available=entry["is_available"],
                image_url=entry["image_url"],
                currency=settings.default_currency,
                tags=entry["tags"],
                prep_time_minutes=entry["prep_time_minutes"],
                db=db,
            )
        inv_doc = inventory_repo.get_inventory_by_menu_item(menu_doc["_id"], db=db)
        if inv_doc is None:
            inventory_repo.create_inventory_record(
                menu_item_id=menu_doc["_id"],
                stock_quantity=entry["stock_quantity"],
                low_stock_threshold=entry["low_stock_threshold"],
                unit=entry["unit"],
                db=db,
            )
        item_map[entry["name"]] = menu_doc
    return item_map


def _seed_sample_orders(
    db: Database,
    customer_doc: dict[str, Any],
    item_map: dict[str, Any],
) -> None:
    sample_orders = [
        {
            "order_number": "ORD-2026-1001",
            "items": [
                {"menu_item_id": item_map["Crispy Zinger Burger"]["_id"], "quantity": 2},
                {"menu_item_id": item_map["Loaded Masala Fries"]["_id"], "quantity": 1},
                {"menu_item_id": item_map["Mint Margarita"]["_id"], "quantity": 2},
            ],
            "status": OrderStatus.COMPLETED,
            "payment_status": PaymentStatus.SIMULATED_PAID,
            "source": OrderSource.CART,
            "notes": "Extra garlic mayo please.",
        },
        {
            "order_number": "ORD-2026-1002",
            "items": [
                {"menu_item_id": item_map["Chicken Karahi (Half)"]["_id"], "quantity": 1},
                {"menu_item_id": item_map["Garlic Naan"]["_id"], "quantity": 3},
                {"menu_item_id": item_map["Hot Gulab Jamun (3 pcs)"]["_id"], "quantity": 1},
            ],
            "status": OrderStatus.PREPARING,
            "payment_status": PaymentStatus.SIMULATED_PAID,
            "source": OrderSource.AI_AGENT,
            "notes": "Medium spice level.",
        },
        {
            "order_number": "ORD-2026-1003",
            "items": [
                {"menu_item_id": item_map["Special Chicken Biryani"]["_id"], "quantity": 2},
                {"menu_item_id": item_map["Chilled Soft Drink (345ml)"]["_id"], "quantity": 2},
            ],
            "status": OrderStatus.PENDING,
            "payment_status": PaymentStatus.CASH_ON_PICKUP,
            "source": OrderSource.AI_AGENT,
            "notes": None,
        },
    ]

    for sample in sample_orders:
        if order_repo.get_order_by_number(sample["order_number"], db=db) is None:
            order_repo.create_order(
                order_number=sample["order_number"],
                customer_id=customer_doc["_id"],
                customer_name=customer_doc["name"],
                customer_email=customer_doc["email"],
                customer_phone=customer_doc.get("phone"),
                requested_items=sample["items"],
                tax_rate=settings.default_tax_rate,
                currency=settings.default_currency,
                payment_status=sample["payment_status"],
                status=sample["status"],
                source=sample["source"],
                notes=sample["notes"],
                db=db,
            )


def _seed_subscription(db: Database, admin_doc: dict[str, Any]) -> None:
    if subscription_repo.get_subscription(db=db) is None:
        subscription_repo.upsert_subscription(
            plan_tier=SubscriptionTier.STANDARD,
            status=SubscriptionStatus.TRIAL,
            trial_days=14,
            updated_by=admin_doc["_id"],
            db=db,
        )


def _seed_vouchers_and_qrs(db: Database) -> None:
    expiry = datetime.now(timezone.utc) + timedelta(days=90)
    sample_vouchers = [
        {
            "code": "WELCOME10",
            "description": "10% off on orders above Rs. 800 (up to Rs. 300 off).",
            "discount_type": VoucherType.PERCENTAGE,
            "discount_value": 10.0,
            "min_order_amount": 800.0,
            "max_discount": 300.0,
            "total_usage_limit": 200,
            "per_customer_limit": 2,
        },
        {
            "code": "SAVE200",
            "description": "Flat Rs. 200 off on orders above Rs. 1,500.",
            "discount_type": VoucherType.FIXED_PKR,
            "discount_value": 200.0,
            "min_order_amount": 1500.0,
            "max_discount": 200.0,
            "total_usage_limit": 100,
            "per_customer_limit": 1,
        },
        {
            "code": "FREEDEL",
            "description": "Free delivery on delivery orders above Rs. 1,000.",
            "discount_type": VoucherType.FREE_DELIVERY,
            "discount_value": 0.0,
            "min_order_amount": 1000.0,
            "max_discount": None,
            "total_usage_limit": 150,
            "per_customer_limit": 3,
        },
    ]
    for v in sample_vouchers:
        if voucher_repo.get_by_code(v["code"], db=db) is None:
            voucher_repo.create_voucher(
                code=v["code"],
                description=v["description"],
                discount_type=v["discount_type"],
                discount_value=v["discount_value"],
                min_order_amount=v["min_order_amount"],
                max_discount=v["max_discount"],
                expiry_date=expiry,
                total_usage_limit=v["total_usage_limit"],
                per_customer_limit=v["per_customer_limit"],
                is_active=True,
                db=db,
            )

    if not qr_repo.list_qr_codes(db=db):
        qr_repo.create_qr(
            token=f"oyqr_{secrets.token_urlsafe(16)}",
            qr_type="restaurant",
            restaurant_key=DEFAULT_RESTAURANT_KEY,
            restaurant_name=DEFAULT_RESTAURANT_NAME,
            table_number=None,
            label="Main Restaurant Counter",
            db=db,
        )
        for tbl in ["1", "2", "3", "4"]:
            qr_repo.create_qr(
                token=f"oyqr_{secrets.token_urlsafe(16)}",
                qr_type="table",
                restaurant_key=DEFAULT_RESTAURANT_KEY,
                restaurant_name=DEFAULT_RESTAURANT_NAME,
                table_number=tbl,
                label=f"Table {tbl}",
                db=db,
            )


def seed_all(db: Database | None = None) -> dict[str, int]:
    """Initialize schema/indexes and idempotently seed all collections."""
    target_db = db if db is not None else get_database()
    init_database(target_db)

    admin_doc, customer_doc = _seed_users(target_db)
    category_map = _seed_categories(target_db)
    item_map = _seed_menu_and_inventory(target_db, category_map)
    _seed_sample_orders(target_db, customer_doc, item_map)
    _seed_subscription(target_db, admin_doc)
    _seed_vouchers_and_qrs(target_db)

    return {
        "users": target_db["users"].count_documents({}),
        "categories": target_db["categories"].count_documents({}),
        "menu_items": target_db["menu_items"].count_documents({}),
        "inventory": target_db["inventory"].count_documents({}),
        "orders": target_db["orders"].count_documents({}),
        "subscriptions": target_db["subscriptions"].count_documents({}),
        "vouchers": target_db["vouchers"].count_documents({}),
        "qr_codes": target_db["qr_codes"].count_documents({}),
    }


def main() -> None:
    connect_to_mongo()
    try:
        counts = seed_all()
        print(f"[seed] Database '{settings.mongo_db_name}' initialized and seeded:")
        for collection_name, count in counts.items():
            print(f"  - {collection_name}: {count} documents")
    finally:
        close_mongo_connection()


if __name__ == "__main__":
    main()
