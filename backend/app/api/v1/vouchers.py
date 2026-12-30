"""Public & Admin REST routes for discount vouchers."""

from typing import Any

from fastapi import APIRouter, Depends, status
from pymongo.database import Database

from app.core.deps import get_current_user, get_db, require_admin
from app.models.voucher import (
    VoucherCreate,
    VoucherResponse,
    VoucherUpdate,
    VoucherValidateRequest,
    VoucherValidationResponse,
)
from app.services import voucher_service

router = APIRouter()


@router.get("/vouchers/available", response_model=list[VoucherResponse], status_code=status.HTTP_200_OK)
def get_available_vouchers(db: Database = Depends(get_db)) -> list[VoucherResponse]:
    """Return currently active, non-expired vouchers available to customers."""
    return voucher_service.list_available_vouchers(db=db)


@router.post("/vouchers/validate", response_model=VoucherValidationResponse, status_code=status.HTTP_200_OK)
def validate_voucher(
    payload: VoucherValidateRequest,
    current_user: dict[str, Any] = Depends(get_current_user),
    db: Database = Depends(get_db),
) -> VoucherValidationResponse:
    """Validate a voucher code and return deterministic backend bill breakdown."""
    return voucher_service.validate_voucher_for_cart(payload, current_user=current_user, db=db)


@router.post("/admin/vouchers", response_model=VoucherResponse, status_code=status.HTTP_201_CREATED)
def create_voucher(
    payload: VoucherCreate,
    _admin: dict[str, Any] = Depends(require_admin),
    db: Database = Depends(get_db),
) -> VoucherResponse:
    """Create a new voucher (admin only)."""
    return voucher_service.create_voucher(payload, db=db, actor=_admin)


@router.get("/admin/vouchers", response_model=list[VoucherResponse], status_code=status.HTTP_200_OK)
def list_admin_vouchers(
    _admin: dict[str, Any] = Depends(require_admin),
    db: Database = Depends(get_db),
) -> list[VoucherResponse]:
    """List all vouchers including inactive/expired ones (admin only)."""
    return voucher_service.list_all_vouchers(db=db)


@router.patch("/admin/vouchers/{voucher_id}", response_model=VoucherResponse, status_code=status.HTTP_200_OK)
def update_voucher(
    voucher_id: str,
    payload: VoucherUpdate,
    _admin: dict[str, Any] = Depends(require_admin),
    db: Database = Depends(get_db),
) -> VoucherResponse:
    """Edit or toggle a voucher (admin only)."""
    return voucher_service.update_voucher(voucher_id, payload, db=db, actor=_admin)


@router.delete("/admin/vouchers/{voucher_id}", status_code=status.HTTP_200_OK)
def delete_voucher(
    voucher_id: str,
    _admin: dict[str, Any] = Depends(require_admin),
    db: Database = Depends(get_db),
) -> dict[str, str]:
    """Delete an unused voucher (admin only)."""
    return voucher_service.delete_voucher(voucher_id, db=db, actor=_admin)
