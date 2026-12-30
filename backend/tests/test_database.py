"""Integration tests for MongoDB schema, indexes, ObjectId refs, and stock safety.

Uses an isolated temporary test database that is dropped after the module finishes,
so the primary `orderyar_db` database is never modified.
"""

from bson import ObjectId
import pytest
from pymongo import MongoClient
from pymongo.errors import DuplicateKeyError, WriteError

from app.core.config import settings
from app.core.database import init_database
from app.repositories import (
    category_repo,
    inventory_repo,
    menu_repo,
    order_repo,
    subscription_repo,
    user_repo,
)
from app.utils.constants import (
    CollectionName,
    OrderSource,
    OrderStatus,
    SubscriptionStatus,
    SubscriptionTier,
    UserRole,
)
from app.utils.exceptions import ConflictError, InsufficientStockError, ValidationError
from seed import seed_all


@pytest.fixture(scope="module")
def test_db():
    client = MongoClient(settings.mongo_uri, serverSelectionTimeoutMS=3000, tz_aware=True)
    db_name = f"{settings.mongo_db_name}_test_suite"
    client.drop_database(db_name)
    db = client[db_name]
    init_database(db)
    yield db
    client.drop_database(db_name)
    client.close()


def test_collections_and_indexes_created(test_db) -> None:
    names = set(test_db.list_collection_names())
    expected = {c.value for c in CollectionName}
    assert expected.issubset(names)

    assert "uniq_users_email" in test_db["users"].index_information()
    assert "uniq_categories_slug" in test_db["categories"].index_information()
    assert "txt_menu_items_search" in test_db["menu_items"].index_information()
    assert "uniq_inventory_menu_item_id" in test_db["inventory"].index_information()
    assert "uniq_orders_order_number" in test_db["orders"].index_information()
    assert "uniq_subscriptions_restaurant_key" in test_db["subscriptions"].index_information()


def test_seed_is_idempotent_and_uses_objectid_refs(test_db) -> None:
    first_counts = seed_all(test_db)
    second_counts = seed_all(test_db)
    assert first_counts == second_counts
    assert first_counts["categories"] == 7
    assert first_counts["menu_items"] == 18
    assert first_counts["inventory"] == 18
    assert first_counts["orders"] == 3
    assert first_counts["subscriptions"] == 1

    # Verify proper ObjectId references across collections
    item = test_db["menu_items"].find_one({"name": "Crispy Zinger Burger"})
    assert item is not None
    assert isinstance(item["category_id"], ObjectId)

    inv = test_db["inventory"].find_one({"menu_item_id": item["_id"]})
    assert inv is not None
    assert isinstance(inv["menu_item_id"], ObjectId)

    order = test_db["orders"].find_one({"order_number": "ORD-2026-1002"})
    assert order is not None
    assert isinstance(order["customer_id"], ObjectId)
    assert isinstance(order["items"][0]["menu_item_id"], ObjectId)
    assert order["source"] == OrderSource.AI_AGENT.value
    assert order["status"] == OrderStatus.PREPARING.value


def test_negative_inventory_blocked_by_repo_and_mongo_validator(test_db) -> None:
    burger = menu_repo.get_menu_item_by_slug("crispy-zinger-burger", db=test_db)
    assert burger is not None

    # 1. Repository rejects direct negative stock set
    with pytest.raises(ValidationError):
        inventory_repo.set_stock_quantity(burger["_id"], -5, db=test_db)

    # 2. MongoDB $jsonSchema validator blocks raw negative update bypassing repository
    with pytest.raises(WriteError):
        test_db["inventory"].update_one(
            {"menu_item_id": burger["_id"]},
            {"$set": {"stock_quantity": -1}},
        )

    # 3. Atomic decrement rejects overselling and keeps stock intact
    before = inventory_repo.get_inventory_by_menu_item(burger["_id"], db=test_db)
    assert before is not None
    qty = before["stock_quantity"]
    with pytest.raises(InsufficientStockError):
        inventory_repo.decrement_stock_atomic(burger["_id"], qty + 1, db=test_db)

    after = inventory_repo.get_inventory_by_menu_item(burger["_id"], db=test_db)
    assert after is not None
    assert after["stock_quantity"] == qty


def test_prices_and_stock_fetched_live_from_mongodb(test_db) -> None:
    biryani = menu_repo.get_menu_item_by_slug("special-chicken-biryani", db=test_db)
    assert biryani is not None

    original_price = biryani["price"]
    test_db["menu_items"].update_one({"_id": biryani["_id"]}, {"$set": {"price": 510.0}})

    priced = order_repo.price_items_from_db(
        [{"menu_item_id": biryani["_id"], "quantity": 2}],
        tax_rate=0.05,
        db=test_db,
    )
    assert priced["items"][0]["unit_price"] == 510.0
    assert priced["subtotal"] == 1020.0
    assert priced["tax_amount"] == 51.0
    assert priced["total"] == 1071.0

    # Restore original seeded price
    test_db["menu_items"].update_one({"_id": biryani["_id"]}, {"$set": {"price": original_price}})


def test_unique_constraints_and_low_stock_query(test_db) -> None:
    with pytest.raises(ConflictError):
        category_repo.create_category(name="BBQ & Grill", db=test_db)

    with pytest.raises(ConflictError):
        user_repo.create_user(
            name="Dup Admin",
            email="admin@orderyar.local",
            password_hash="hashedpassword12345",
            role=UserRole.ADMIN,
            db=test_db,
        )

    low_stock = inventory_repo.list_low_stock_items(db=test_db)
    low_names = {entry["menu_item_name"] for entry in low_stock}
    assert "Mutton Karahi (Half)" in low_names
    assert "Peshawari Chapli Kebab (2 pcs)" in low_names
    assert "Kashmiri Pink Chai" in low_names

    sub = subscription_repo.get_subscription(db=test_db)
    assert sub is not None
    assert sub["plan_tier"] == SubscriptionTier.STANDARD.value
    assert sub["status"] == SubscriptionStatus.TRIAL.value
    assert sub["is_simulated"] is True
    assert isinstance(sub["updated_by"], ObjectId)

    with pytest.raises(DuplicateKeyError):
        test_db["subscriptions"].insert_one(
            {k: v for k, v in sub.items() if k != "_id"}
        )
