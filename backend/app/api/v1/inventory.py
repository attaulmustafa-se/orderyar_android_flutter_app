"""Inventory and live stock availability REST routes."""

from typing import Any

from fastapi import APIRouter, Depends, Query, status
from pymongo.database import Database

from app.core.deps import get_db, require_admin
from app.models.inventory import (
    InventoryAdjust,
    InventoryResponse,
    StockCheckBatchRequest,
    StockCheckResult,
)
from app.services import inventory_service

router = APIRouter()


@router.get("", response_model=list[InventoryResponse], status_code=status.HTTP_200_OK)
def get_inventory(
    low_stock_only: bool = Query(default=False, description="Return only low/out-of-stock items."),
    _admin: dict[str, Any] = Depends(require_admin),
    db: Database = Depends(get_db),
) -> list[InventoryResponse]:
    """Retrieve live inventory levels enriched with menu item details (admin only)."""
    return inventory_service.get_inventory_list(low_stock_only=low_stock_only, db=db)


@router.patch("/{menu_item_id}", response_model=InventoryResponse, status_code=status.HTTP_200_OK)
def update_stock(
    menu_item_id: str,
    payload: InventoryAdjust,
    _admin: dict[str, Any] = Depends(require_admin),
    db: Database = Depends(get_db),
) -> InventoryResponse:
    """Update live stock quantity for a menu item (admin only, never negative)."""
    return inventory_service.update_stock(menu_item_id, payload, db=db, actor=_admin)


@router.get(
    "/check/{menu_item_id}",
    response_model=StockCheckResult,
    status_code=status.HTTP_200_OK,
)
def check_single_stock(
    menu_item_id: str,
    quantity: int = Query(default=1, ge=1),
    db: Database = Depends(get_db),
) -> StockCheckResult:
    """Check live availability and stock count for a single menu item."""
    return inventory_service.check_item_stock(menu_item_id, quantity=quantity, db=db)


@router.post("/check", response_model=list[StockCheckResult], status_code=status.HTTP_200_OK)
def check_batch_stock(
    payload: StockCheckBatchRequest,
    db: Database = Depends(get_db),
) -> list[StockCheckResult]:
    """Check live availability and stock counts for multiple items."""
    return inventory_service.check_batch_stock(payload.items, db=db)
