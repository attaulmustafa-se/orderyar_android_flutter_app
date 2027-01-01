"""PyMongo repository for the `orders` collection."""

from typing import Any

from bson import ObjectId
from pymongo import DESCENDING, ReturnDocument
from pymongo.collection import Collection
from pymongo.database import Database
from pymongo.errors import DuplicateKeyError

from app.core.database import get_database
from app.repositories import menu_repo
from app.utils.constants import (
    CancellationRequestStatus,
    CollectionName,
    DEFAULT_CURRENCY,
    OrderSource,
    OrderStatus,
    OrderType,
    PaymentStatus,
)
from app.utils.exceptions import ConflictError, NotFoundError, ValidationError
from app.utils.helpers import to_object_id, utc_now


def _col(db: Database | None = None) -> Collection[dict[str, Any]]:
    return (db if db is not None else get_database())[CollectionName.ORDERS.value]


def price_items_from_db(
    requested_items: list[dict[str, Any]],
    tax_rate: float = 0.0,
    db: Database | None = None,
) -> dict[str, Any]:
    """Build order item snapshots and totals strictly from live MongoDB menu prices."""
    if not requested_items:
        raise ValidationError("Order must contain at least one item.")

    verified_items: list[dict[str, Any]] = []
    subtotal = 0.0

    for entry in requested_items:
        item_id = to_object_id(entry["menu_item_id"], "menu_item_id")
        quantity = int(entry["quantity"])
        if quantity <= 0:
            raise ValidationError("Item quantity must be at least 1.")

        live_item = menu_repo.get_live_price_and_stock(item_id, db=db)
        if live_item is None:
            raise NotFoundError(f"Menu item '{item_id}' not found in MongoDB.")

        base_price = float(live_item["price"])
        sale_pct = max(0.0, min(90.0, float(live_item.get("sale_percent", 0.0) or 0.0)))
        unit_price = (
            round(base_price * (1.0 - sale_pct / 100.0), 2)
            if sale_pct > 0
            else round(base_price, 2)
        )
        line_total = round(unit_price * quantity, 2)
        subtotal += line_total
        note = entry.get("notes")
        verified_items.append(
            {
                "menu_item_id": item_id,
                "name": live_item["name"],
                "unit_price": unit_price,
                "quantity": quantity,
                "line_total": line_total,
                "notes": str(note).strip()[:200] if note and str(note).strip() else None,
            }
        )

    subtotal = round(subtotal, 2)
    tax_amount = round(subtotal * float(tax_rate), 2)
    total = round(subtotal + tax_amount, 2)
    return {
        "items": verified_items,
        "subtotal": subtotal,
        "tax_rate": float(tax_rate),
        "tax_amount": tax_amount,
        "total": total,
    }


def create_order(
    *,
    order_number: str,
    customer_name: str,
    requested_items: list[dict[str, Any]],
    customer_id: str | ObjectId | None = None,
    customer_email: str | None = None,
    customer_phone: str | None = None,
    tax_rate: float = 0.0,
    delivery_fee: float = 0.0,
    discount_amount: float = 0.0,
    voucher_code: str | None = None,
    voucher_id: ObjectId | None = None,
    currency: str = DEFAULT_CURRENCY,
    payment_status: PaymentStatus = PaymentStatus.SIMULATED_UNPAID,
    status: OrderStatus = OrderStatus.PENDING,
    source: OrderSource = OrderSource.CART,
    order_type: OrderType = OrderType.TAKEAWAY,
    table_number: str | None = None,
    qr_token: str | None = None,
    notes: str | None = None,
    delivery_location: dict[str, Any] | None = None,
    estimated_minutes: int | None = None,
    precomputed_bill: dict[str, Any] | None = None,
    db: Database | None = None,
) -> dict[str, Any]:
    """Insert an order whose item prices and totals are verified from MongoDB."""
    totals = (
        precomputed_bill
        if precomputed_bill is not None
        else price_items_from_db(requested_items, tax_rate=tax_rate, db=db)
    )
    now = utc_now()
    eff_delivery = round(float(totals.get("delivery_fee", delivery_fee)), 2)
    eff_discount = round(float(totals.get("discount_amount", discount_amount)), 2)
    eff_total = round(max(0.0, float(totals["total"])), 2)
    doc: dict[str, Any] = {
        "order_number": order_number.strip(),
        "customer_id": to_object_id(customer_id, "customer_id") if customer_id else None,
        "customer": {
            "name": customer_name.strip(),
            "email": customer_email.strip().lower() if customer_email else None,
            "phone": customer_phone.strip() if customer_phone else None,
        },
        "items": totals["items"],
        "subtotal": totals["subtotal"],
        "delivery_fee": eff_delivery,
        "tax_rate": totals["tax_rate"],
        "tax_amount": totals["tax_amount"],
        "discount_amount": eff_discount,
        "voucher_code": voucher_code,
        "voucher_id": voucher_id,
        "total": eff_total,
        "currency": currency,
        "payment_status": payment_status.value if isinstance(payment_status, PaymentStatus) else payment_status,
        "status": status.value if isinstance(status, OrderStatus) else status,
        "source": source.value if isinstance(source, OrderSource) else source,
        "order_type": order_type.value if isinstance(order_type, OrderType) else order_type,
        "table_number": table_number.strip() if table_number and table_number.strip() else None,
        "qr_token": qr_token.strip() if qr_token and qr_token.strip() else None,
        "cancellation_status": CancellationRequestStatus.NO_REQUEST.value,
        "stock_restored": False,
        "notes": notes.strip() if notes and notes.strip() else None,
        "delivery_location": delivery_location,
        "estimated_minutes": estimated_minutes,
        "status_history": [
            {
                "status": status.value if isinstance(status, OrderStatus) else status,
                "changed_at": now,
                "note": "Order created",
            }
        ],
        "created_at": now,
        "updated_at": now,
    }
    try:
        result = _col(db).insert_one(doc)
    except DuplicateKeyError as exc:
        raise ConflictError(f"Order '{doc['order_number']}' already exists.") from exc
    doc["_id"] = result.inserted_id
    return doc


def get_order_by_id(order_id: str | ObjectId, db: Database | None = None) -> dict[str, Any] | None:
    return _col(db).find_one({"_id": to_object_id(order_id, "order_id")})


def get_order_by_number(order_number: str, db: Database | None = None) -> dict[str, Any] | None:
    return _col(db).find_one({"order_number": order_number.strip()})


def update_order_status(
    order_id: str | ObjectId,
    new_status: OrderStatus,
    note: str | None = None,
    db: Database | None = None,
) -> dict[str, Any]:
    """Update an order's status and append an audit trail entry."""
    oid = to_object_id(order_id, "order_id")
    now = utc_now()
    history_entry = {
        "status": new_status.value,
        "changed_at": now,
        "note": note.strip() if note else f"Status updated to {new_status.value}",
    }
    updated = _col(db).find_one_and_update(
        {"_id": oid},
        {
            "$set": {"status": new_status.value, "updated_at": now},
            "$push": {"status_history": history_entry},
        },
        return_document=ReturnDocument.AFTER,
    )
    if updated is None:
        raise NotFoundError(f"Order '{order_id}' not found.")
    return updated


def list_orders(
    status: OrderStatus | None = None,
    customer_id: str | ObjectId | None = None,
    limit: int = 50,
    db: Database | None = None,
) -> list[dict[str, Any]]:
    query: dict[str, Any] = {}
    if status is not None:
        query["status"] = status.value
    if customer_id is not None:
        query["customer_id"] = to_object_id(customer_id, "customer_id")
    return list(_col(db).find(query).sort("created_at", DESCENDING).limit(limit))
