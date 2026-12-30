"""Unit tests for deterministic billing edge cases, Cloudinary storage selection, and runtime security."""

import pytest

from app.core.config import Settings
from app.repositories import menu_repo
from app.services import billing_service, upload_service
from app.utils.constants import OrderType, VoucherType


def _item_id(api_db, name: str) -> str:
    rows = menu_repo.get_menu_with_inventory(search=name, db=api_db)
    return str(next(r for r in rows if r["name"] == name)["_id"])


def test_billing_percentage_cap_and_notes_merge(api_db):
    burger_id = _item_id(api_db, "Crispy Zinger Burger")
    voucher = {
        "_id": "v1",
        "code": "BIGPCT",
        "discount_type": VoucherType.PERCENTAGE.value,
        "discount_value": 50.0,
        "max_discount": 250.0,
    }
    bill = billing_service.calculate_order_bill(
        requested_items=[
            {"menu_item_id": burger_id, "quantity": 2, "notes": "No mayo"},
        ],
        order_type=OrderType.DELIVERY,
        voucher=voucher,
        tax_rate=0.10,
        db=api_db,
    )
    assert bill["discount_amount"] == 250.0
    assert bill["delivery_fee"] == 150.0
    assert bill["tax_amount"] == round(bill["subtotal"] * 0.10, 2)
    assert bill["total"] == round(bill["subtotal"] + bill["delivery_fee"] + bill["tax_amount"] - 250.0, 2)
    assert bill["items"][0]["notes"] == "No mayo"


def test_billing_fixed_discount_never_negative_and_free_delivery(api_db):
    burger_id = _item_id(api_db, "Crispy Zinger Burger")
    huge_fixed = {
        "_id": "v2",
        "code": "HUGE",
        "discount_type": VoucherType.FIXED_PKR.value,
        "discount_value": 99999.0,
        "max_discount": None,
    }
    bill_neg = billing_service.calculate_order_bill(
        requested_items=[{"menu_item_id": burger_id, "quantity": 1}],
        order_type=OrderType.TAKEAWAY,
        voucher=huge_fixed,
        tax_rate=0.0,
        db=api_db,
    )
    assert bill_neg["total"] == 0.0
    assert bill_neg["discount_amount"] == bill_neg["subtotal"]

    free_del = {
        "_id": "v3",
        "code": "FREEDEL",
        "discount_type": VoucherType.FREE_DELIVERY.value,
        "discount_value": 0.0,
        "max_discount": None,
    }
    bill_del = billing_service.calculate_order_bill(
        requested_items=[{"menu_item_id": burger_id, "quantity": 2}],
        order_type=OrderType.DELIVERY,
        voucher=free_del,
        tax_rate=0.0,
        db=api_db,
    )
    assert bill_del["delivery_fee"] == 150.0
    assert bill_del["discount_amount"] == 150.0
    assert bill_del["total"] == bill_del["subtotal"]


def test_cloudinary_storage_factory_selection(monkeypatch):
    monkeypatch.setattr(upload_service.settings, "cloudinary_cloud_name", "")
    monkeypatch.setattr(upload_service.settings, "cloudinary_api_key", "")
    monkeypatch.setattr(upload_service.settings, "cloudinary_api_secret", "")
    assert upload_service.get_storage_backend().name == "local"
    assert upload_service.get_model_storage_backend() is None

    monkeypatch.setattr(upload_service.settings, "cloudinary_cloud_name", "demo-cloud")
    monkeypatch.setattr(upload_service.settings, "cloudinary_api_key", "123456")
    monkeypatch.setattr(upload_service.settings, "cloudinary_api_secret", "secret-xyz")
    assert upload_service.get_storage_backend().name == "cloudinary"
    assert upload_service.get_model_storage_backend().name == "cloudinary"


def test_production_security_rejects_weak_jwt_and_wildcard_cors():
    weak = Settings(environment="production", jwt_secret_key="dev-only-insecure-secret-key-change-in-env-32bytes", cors_origins="*,https://admin.orderyar.com")
    with pytest.raises(RuntimeError):
        weak.validate_runtime_security()
    assert "*" not in weak.cors_origins_list
    assert "https://admin.orderyar.com" in weak.cors_origins_list

    strong = Settings(environment="production", jwt_secret_key="A" * 48, cors_origins="https://admin.orderyar.com")
    strong.validate_runtime_security()
