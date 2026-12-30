"""Idempotent demo history seeder populating 10 days of realistic orders
so the Admin Web Sales Revenue AreaChart renders a rich trend curve.

Usage:
    cd backend
    .\\venv\\Scripts\\python.exe seed_demo_history.py
"""

from datetime import datetime, timedelta, timezone

from app.core.database import close_mongo_connection, connect_to_mongo, get_database
from app.repositories import menu_repo, order_repo, user_repo
from app.utils.constants import OrderSource, OrderStatus, OrderType, PaymentStatus


DEMO_ORDERS = [
    ("ORD-HIST-D09A", 9, [("Crispy Zinger Burger", 2), ("Mint Margarita", 2)], OrderSource.CART, OrderType.TAKEAWAY),
    ("ORD-HIST-D08A", 8, [("Chicken Karahi (Half)", 1), ("Garlic Naan", 3)], OrderSource.AI_AGENT, OrderType.DINE_IN),
    ("ORD-HIST-D07A", 7, [("Special Chicken Biryani", 3), ("Chilled Soft Drink (345ml)", 3)], OrderSource.CART, OrderType.DELIVERY),
    ("ORD-HIST-D06A", 6, [("Chicken Malai Boti (6 pcs)", 2), ("Loaded Masala Fries", 1)], OrderSource.AI_AGENT, OrderType.TAKEAWAY),
    ("ORD-HIST-D05A", 5, [("Beef Seekh Kebab (4 pcs)", 2), ("Chicken Tikka (Leg Piece)", 2)], OrderSource.QR, OrderType.DINE_IN),
    ("ORD-HIST-D04A", 4, [("Crispy Zinger Burger", 4), ("Loaded Masala Fries", 2)], OrderSource.AI_AGENT, OrderType.DELIVERY),
    ("ORD-HIST-D03A", 3, [("Chicken Karahi (Half)", 2), ("Special Chicken Biryani", 2)], OrderSource.CART, OrderType.DINE_IN),
    ("ORD-HIST-D02A", 2, [("Chicken Tikka (Leg Piece)", 3), ("Mint Margarita", 3)], OrderSource.QR, OrderType.DINE_IN),
    ("ORD-HIST-D01A", 1, [("Crispy Zinger Burger", 3), ("Hot Gulab Jamun (3 pcs)", 2)], OrderSource.AI_AGENT, OrderType.TAKEAWAY),
]


def seed_history():
    connect_to_mongo()
    try:
        db = get_database()
        customer = user_repo.get_user_by_email("customer@orderyar.local", db=db)
        if not customer:
            raise RuntimeError("Run seed.py first so customer@orderyar.local exists.")
        all_items = {i["name"]: i for i in menu_repo.get_menu_with_inventory(db=db)}
        created = 0
        now = datetime.now(timezone.utc)

        for order_num, days_ago, lines, source, otype in DEMO_ORDERS:
            if order_repo.get_order_by_number(order_num, db=db) is not None:
                continue
            req_items = [
                {"menu_item_id": all_items[name]["_id"], "quantity": qty}
                for name, qty in lines
                if name in all_items
            ]
            if not req_items:
                continue
            doc = order_repo.create_order(
                order_number=order_num,
                customer_id=customer["_id"],
                customer_name=customer["name"],
                customer_email=customer["email"],
                customer_phone=customer.get("phone"),
                requested_items=req_items,
                payment_status=PaymentStatus.SIMULATED_PAID,
                status=OrderStatus.COMPLETED,
                source=source,
                order_type=otype,
                table_number="2" if otype == OrderType.DINE_IN else None,
                notes="Seeded historical demo order for trend chart.",
                db=db,
            )
            past_dt = (now - timedelta(days=days_ago)).replace(hour=18, minute=30, second=0, microsecond=0)
            db["orders"].update_one(
                {"_id": doc["_id"]},
                {"$set": {"created_at": past_dt, "updated_at": past_dt}},
            )
            created += 1

        print(f"Seeded {created} historical demo orders (total orders now: {db['orders'].count_documents({})}).")
    finally:
        close_mongo_connection()


if __name__ == "__main__":
    seed_history()
