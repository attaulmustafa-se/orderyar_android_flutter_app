"""Voucher management, validation, and atomic redemption service."""

from __future__ import annotations

from datetime import datetime, timezone
from typing import Any

from bson import ObjectId
from pymongo.database import Database

from app.models.voucher import (
    VoucherCreate,
    VoucherResponse,
    VoucherUpdate,
    VoucherValidateRequest,
    VoucherValidationResponse,
)
from app.repositories import voucher_repo
from app.services import audit_service, billing_service
from app.utils.constants import OrderType, VoucherType
from app.utils.exceptions import ConflictError, NotFoundError, ValidationError
from app.utils.helpers import utc_now


def _as_utc(dt: datetime | None) -> datetime | None:
    if dt is None:
        return None
    if dt.tzinfo is None:
        return dt.replace(tzinfo=timezone.utc)
    return dt.astimezone(timezone.utc)


def to_voucher_response(doc: dict[str, Any]) -> VoucherResponse:
    return VoucherResponse(
        id=str(doc["_id"]),
        code=doc["code"],
        description=doc["description"],
        discount_type=VoucherType(doc["discount_type"]),
        discount_value=float(doc["discount_value"]),
        min_order_amount=float(doc.get("min_order_amount", 0.0)),
        max_discount=float(doc["max_discount"]) if doc.get("max_discount") is not None else None,
        start_date=doc.get("start_date"),
        expiry_date=doc.get("expiry_date"),
        total_usage_limit=doc.get("total_usage_limit"),
        per_customer_limit=int(doc.get("per_customer_limit", 1)),
        used_count=int(doc.get("used_count", 0)),
        is_active=bool(doc.get("is_active", False)),
        created_at=doc["created_at"],
        updated_at=doc["updated_at"],
    )


def _validate_voucher_config(
    *,
    discount_type: VoucherType,
    discount_value: float,
    start_date: datetime | None,
    expiry_date: datetime | None,
) -> None:
    if discount_type == VoucherType.PERCENTAGE and not (0 < discount_value <= 100):
        raise ValidationError("Percentage discount value must be between 1 and 100.")
    if discount_type == VoucherType.FIXED_PKR and discount_value <= 0:
        raise ValidationError("Fixed PKR discount value must be greater than 0.")
    if start_date and expiry_date and _as_utc(expiry_date) <= _as_utc(start_date):
        raise ValidationError("Expiry date must be after start date.")


def create_voucher(
    payload: VoucherCreate,
    db: Database | None = None,
    actor: dict[str, Any] | None = None,
) -> VoucherResponse:
    _validate_voucher_config(
        discount_type=payload.discount_type,
        discount_value=payload.discount_value,
        start_date=payload.start_date,
        expiry_date=payload.expiry_date,
    )
    doc = voucher_repo.create_voucher(
        code=payload.code,
        description=payload.description,
        discount_type=payload.discount_type,
        discount_value=0.0 if payload.discount_type == VoucherType.FREE_DELIVERY else payload.discount_value,
        min_order_amount=payload.min_order_amount,
        max_discount=payload.max_discount,
        start_date=_as_utc(payload.start_date),
        expiry_date=_as_utc(payload.expiry_date),
        total_usage_limit=payload.total_usage_limit,
        per_customer_limit=payload.per_customer_limit,
        is_active=payload.is_active,
        db=db,
    )
    audit_service.log_event(
        module="vouchers",
        action="voucher.created",
        summary=f"Created voucher '{doc['code']}' ({doc['discount_type']})",
        actor=actor,
        entity_type="voucher",
        entity_id=doc["code"],
        details={"discount_value": float(doc["discount_value"]), "is_active": bool(doc.get("is_active"))},
        db=db,
    )
    return to_voucher_response(doc)


def list_all_vouchers(db: Database | None = None) -> list[VoucherResponse]:
    return [to_voucher_response(d) for d in voucher_repo.list_vouchers(active_only=False, db=db)]


def list_available_vouchers(db: Database | None = None) -> list[VoucherResponse]:
    """Return currently active, non-expired vouchers within usage limit."""
    now = utc_now()
    docs = voucher_repo.list_vouchers(active_only=True, db=db)
    eligible: list[VoucherResponse] = []
    for doc in docs:
        start = _as_utc(doc.get("start_date"))
        expiry = _as_utc(doc.get("expiry_date"))
        total_limit = doc.get("total_usage_limit")
        if start and now < start:
            continue
        if expiry and now > expiry:
            continue
        if total_limit is not None and int(doc.get("used_count", 0)) >= int(total_limit):
            continue
        eligible.append(to_voucher_response(doc))
    return eligible


def update_voucher(
    voucher_id: str,
    payload: VoucherUpdate,
    db: Database | None = None,
    actor: dict[str, Any] | None = None,
) -> VoucherResponse:
    existing = voucher_repo.get_by_id(voucher_id, db=db)
    if existing is None:
        raise NotFoundError(f"Voucher '{voucher_id}' not found.")

    updates = payload.model_dump(exclude_none=True)
    if "start_date" in updates:
        updates["start_date"] = _as_utc(updates["start_date"])
    if "expiry_date" in updates:
        updates["expiry_date"] = _as_utc(updates["expiry_date"])

    eff_type = VoucherType(updates.get("discount_type", existing["discount_type"]))
    eff_value = float(updates.get("discount_value", existing["discount_value"]))
    eff_start = updates.get("start_date", existing.get("start_date"))
    eff_expiry = updates.get("expiry_date", existing.get("expiry_date"))
    _validate_voucher_config(
        discount_type=eff_type,
        discount_value=eff_value,
        start_date=eff_start,
        expiry_date=eff_expiry,
    )
    if not updates:
        return to_voucher_response(existing)
    updated = voucher_repo.update_voucher(voucher_id, updates, db=db)
    audit_service.log_event(
        module="vouchers",
        action="voucher.updated",
        summary=f"Updated voucher '{updated['code']}'",
        actor=actor,
        entity_type="voucher",
        entity_id=updated["code"],
        details={"changed_fields": sorted(updates.keys()), "is_active": bool(updated.get("is_active"))},
        db=db,
    )
    return to_voucher_response(updated)


def delete_voucher(
    voucher_id: str,
    db: Database | None = None,
    actor: dict[str, Any] | None = None,
) -> dict[str, str]:
    existing = voucher_repo.get_by_id(voucher_id, db=db)
    if existing is None:
        raise NotFoundError(f"Voucher '{voucher_id}' not found.")
    if int(existing.get("used_count", 0)) > 0:
        raise ConflictError(
            "Cannot delete a voucher that has already been redeemed. Deactivate it instead."
        )
    voucher_repo.delete_voucher(voucher_id, db=db)
    audit_service.log_event(
        module="vouchers",
        action="voucher.deleted",
        summary=f"Deleted voucher '{existing['code']}'",
        actor=actor,
        entity_type="voucher",
        entity_id=existing["code"],
        db=db,
    )
    return {"message": f"Voucher '{existing['code']}' deleted.", "id": str(existing["_id"])}


def check_voucher_eligibility(
    *,
    code: str,
    subtotal: float,
    order_type: OrderType,
    customer_id: ObjectId,
    db: Database | None = None,
) -> dict[str, Any]:
    """Validate every voucher rule on the backend and return the voucher doc."""
    normalized = code.strip().upper()
    voucher = voucher_repo.get_by_code(normalized, db=db)
    if voucher is None:
        raise NotFoundError(f"Voucher '{normalized}' was not found.")
    if not voucher.get("is_active", False):
        raise ValidationError(f"Voucher '{normalized}' is currently inactive.")

    now = utc_now()
    start = _as_utc(voucher.get("start_date"))
    expiry = _as_utc(voucher.get("expiry_date"))
    if start and now < start:
        raise ValidationError(f"Voucher '{normalized}' is not active yet.")
    if expiry and now > expiry:
        raise ValidationError(f"Voucher '{normalized}' has expired.")

    min_order = float(voucher.get("min_order_amount", 0.0))
    if subtotal < min_order:
        raise ValidationError(
            f"Minimum order amount for '{normalized}' is Rs. {min_order:,.0f}."
        )

    total_limit = voucher.get("total_usage_limit")
    if total_limit is not None and int(voucher.get("used_count", 0)) >= int(total_limit):
        raise ConflictError(f"Voucher '{normalized}' has reached its total usage limit.")

    per_customer = int(voucher.get("per_customer_limit", 1))
    already_used = voucher_repo.count_customer_redemptions(voucher["_id"], customer_id, db=db)
    if already_used >= per_customer:
        raise ConflictError(
            f"You have already used voucher '{normalized}' the maximum allowed times ({per_customer})."
        )

    if (
        VoucherType(voucher["discount_type"]) == VoucherType.FREE_DELIVERY
        and order_type != OrderType.DELIVERY
    ):
        raise ValidationError(
            f"Voucher '{normalized}' applies only to Delivery orders."
        )

    return voucher


def validate_voucher_for_cart(
    payload: VoucherValidateRequest,
    current_user: dict[str, Any],
    db: Database | None = None,
) -> VoucherValidationResponse:
    """Validate voucher and return exact deterministic bill breakdown."""
    requested_items = [
        {"menu_item_id": i.menu_item_id, "quantity": int(i.quantity)}
        for i in payload.items
    ]
    base_bill = billing_service.calculate_order_bill(
        requested_items=requested_items,
        order_type=payload.order_type,
        voucher=None,
        db=db,
    )
    voucher = check_voucher_eligibility(
        code=payload.code,
        subtotal=base_bill["subtotal"],
        order_type=payload.order_type,
        customer_id=current_user["_id"],
        db=db,
    )
    discounted = billing_service.calculate_order_bill(
        requested_items=requested_items,
        order_type=payload.order_type,
        voucher=voucher,
        db=db,
    )
    return VoucherValidationResponse(
        valid=True,
        code=voucher["code"],
        discount_type=VoucherType(voucher["discount_type"]),
        description=voucher["description"],
        subtotal=discounted["subtotal"],
        delivery_fee=discounted["delivery_fee"],
        tax_rate=discounted["tax_rate"],
        tax_amount=discounted["tax_amount"],
        discount_amount=discounted["discount_amount"],
        total=discounted["total"],
        currency=discounted["currency"],
        message=f"Voucher '{voucher['code']}' applied — you save Rs. {discounted['discount_amount']:,.0f}.",
    )
