"""Menu browsing, search, and admin CRUD REST routes."""

from typing import Any

from fastapi import APIRouter, Body, Depends, Query, status
from pymongo.database import Database

from app.core.deps import get_db, require_admin
from app.models.menu import (
    AvailabilityToggleRequest,
    BulkSaleRequest,
    MenuItemCreate,
    MenuItemResponse,
    MenuItemUpdate,
)
from app.services import menu_service

router = APIRouter()


@router.get("", response_model=list[MenuItemResponse], status_code=status.HTTP_200_OK)
def list_menu_items(
    category_id: str | None = Query(default=None),
    search: str | None = Query(default=None, description="Full-text search across name, description, tags."),
    available_only: bool = Query(default=False),
    max_price: float | None = Query(default=None, ge=0),
    db: Database = Depends(get_db),
) -> list[MenuItemResponse]:
    """Return all menu items with live category names and MongoDB stock counts."""
    return menu_service.list_menu_items(
        category_id=category_id,
        search=search,
        available_only=available_only,
        max_price=max_price,
        db=db,
    )


@router.post("/bulk-sale", status_code=status.HTTP_200_OK)
def apply_bulk_sale(
    payload: BulkSaleRequest,
    _admin: dict[str, Any] = Depends(require_admin),
    db: Database = Depends(get_db),
) -> dict[str, Any]:
    """Apply or clear a percentage sale across selected menu items (admin only)."""
    return menu_service.bulk_set_sale(payload, db=db, actor=_admin)


@router.get("/{item_id}", response_model=MenuItemResponse, status_code=status.HTTP_200_OK)
def get_menu_item(item_id: str, db: Database = Depends(get_db)) -> MenuItemResponse:
    """Return a single menu item with live price and stock from MongoDB."""
    return menu_service.get_menu_item(item_id, db=db)


@router.post("", response_model=MenuItemResponse, status_code=status.HTTP_201_CREATED)
def create_menu_item(
    payload: MenuItemCreate,
    _admin: dict[str, Any] = Depends(require_admin),
    db: Database = Depends(get_db),
) -> MenuItemResponse:
    """Create a menu item and initialize its inventory record (admin only)."""
    return menu_service.create_menu_item(payload, db=db, actor=_admin)


@router.patch("/{item_id}", response_model=MenuItemResponse, status_code=status.HTTP_200_OK)
def update_menu_item(
    item_id: str,
    payload: MenuItemUpdate,
    _admin: dict[str, Any] = Depends(require_admin),
    db: Database = Depends(get_db),
) -> MenuItemResponse:
    """Update a menu item's details or price (admin only)."""
    return menu_service.update_menu_item(item_id, payload, db=db, actor=_admin)


@router.patch("/{item_id}/availability", response_model=MenuItemResponse, status_code=status.HTTP_200_OK)
def toggle_availability(
    item_id: str,
    payload: AvailabilityToggleRequest | None = Body(default=None),
    _admin: dict[str, Any] = Depends(require_admin),
    db: Database = Depends(get_db),
) -> MenuItemResponse:
    """Toggle or explicitly set a menu item's availability (admin only)."""
    return menu_service.toggle_menu_availability(item_id, payload=payload, db=db, actor=_admin)


@router.delete("/{item_id}", status_code=status.HTTP_200_OK)
def delete_menu_item(
    item_id: str,
    _admin: dict[str, Any] = Depends(require_admin),
    db: Database = Depends(get_db),
) -> dict[str, str]:
    """Delete a menu item and its linked inventory record (admin only)."""
    return menu_service.delete_menu_item(item_id, db=db, actor=_admin)
