"""Deterministic server-side billing engine for Orderyar.

Every price, tax, delivery fee, voucher discount, and final payable amount is
computed exclusively here from live MongoDB values — never from client or AI text.
"""

from __future__ import annotations

from typing import Any

from pymongo.database import Database

from app.core.config import settings
from app.repositories import order_repo
from app.utils.constants import OrderType, VoucherType


def compute_delivery_fee(order_type: OrderType) -> float:
    """Return configured delivery fee only for delivery orders."""
    if order_type == OrderType.DELIVERY:
        return round(float(settings.default_delivery_fee), 2)
    return 0.0


def compute_discount_amount(
    *,
    voucher: dict[str, Any],
    subtotal: float,
    delivery_fee: float,
) -> float:
    """Compute bounded discount for percentage, fixed_pkr, or free_delivery vouchers."""
    vtype = VoucherType(voucher["discount_type"])
    value = float(voucher.get("discount_value", 0.0))
    max_disc = voucher.get("max_discount")

    if vtype == VoucherType.PERCENTAGE:
        raw = subtotal * (min(max(value, 0.0), 100.0) / 100.0)
        if max_disc is not None:
            raw = min(raw, float(max_disc))
        return round(min(max(raw, 0.0), subtotal), 2)

    if vtype == VoucherType.FIXED_PKR:
        raw = max(value, 0.0)
        if max_disc is not None:
            raw = min(raw, float(max_disc))
        return round(min(raw, subtotal), 2)

    if vtype == VoucherType.FREE_DELIVERY:
        return round(max(delivery_fee, 0.0), 2)

    return 0.0


def calculate_order_bill(
    *,
    requested_items: list[dict[str, Any]],
    order_type: OrderType = OrderType.TAKEAWAY,
    voucher: dict[str, Any] | None = None,
    tax_rate: float | None = None,
    db: Database | None = None,
) -> dict[str, Any]:
    """Price items strictly from MongoDB and apply optional validated voucher safely."""
    effective_tax = settings.default_tax_rate if tax_rate is None else float(tax_rate)
    base = order_repo.price_items_from_db(requested_items, tax_rate=effective_tax, db=db)

    # Preserve optional item-level notes alongside verified DB snapshots
    notes_by_item: dict[str, str] = {}
    for entry in requested_items:
        note = entry.get("notes")
        if note and str(note).strip():
            key = str(entry["menu_item_id"])
            existing = notes_by_item.get(key)
            cleaned = str(note).strip()[:200]
            notes_by_item[key] = f"{existing}; {cleaned}"[:200] if existing else cleaned

    for snap in base["items"]:
        snap["notes"] = notes_by_item.get(str(snap["menu_item_id"]))

    subtotal = round(float(base["subtotal"]), 2)
    delivery_fee = compute_delivery_fee(order_type)
    tax_amount = round(float(base["tax_amount"]), 2)

    discount_amount = 0.0
    voucher_code: str | None = None
    voucher_id = None
    if voucher is not None:
        discount_amount = compute_discount_amount(
            voucher=voucher,
            subtotal=subtotal,
            delivery_fee=delivery_fee,
        )
        voucher_code = voucher["code"]
        voucher_id = voucher["_id"]

    # Guarantee total can never become negative
    gross = round(subtotal + delivery_fee + tax_amount, 2)
    total = round(max(0.0, gross - discount_amount), 2)

    return {
        "items": base["items"],
        "subtotal": subtotal,
        "delivery_fee": delivery_fee,
        "tax_rate": float(effective_tax),
        "tax_amount": tax_amount,
        "discount_amount": discount_amount,
        "voucher_code": voucher_code,
        "voucher_id": voucher_id,
        "total": total,
        "currency": settings.default_currency,
    }
