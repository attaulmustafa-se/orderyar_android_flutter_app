"""Food categories REST routes (public read, admin CRUD)."""

from typing import Any

from fastapi import APIRouter, Depends, Query, status
from pymongo.database import Database

from app.core.deps import get_db, require_admin
from app.models.category import CategoryCreate, CategoryResponse, CategoryUpdate
from app.services import category_service

router = APIRouter()


@router.get("", response_model=list[CategoryResponse], status_code=status.HTTP_200_OK)
def list_categories(
    active_only: bool = Query(default=True, description="Filter to active categories only."),
    db: Database = Depends(get_db),
) -> list[CategoryResponse]:
    """Return all restaurant menu categories ordered by display order."""
    return category_service.get_all_categories(active_only=active_only, db=db)


@router.post("", response_model=CategoryResponse, status_code=status.HTTP_201_CREATED)
def create_category(
    payload: CategoryCreate,
    _admin: dict[str, Any] = Depends(require_admin),
    db: Database = Depends(get_db),
) -> CategoryResponse:
    """Create a new menu category (admin only)."""
    return category_service.create_category(payload, db=db)


@router.patch("/{category_id}", response_model=CategoryResponse, status_code=status.HTTP_200_OK)
def update_category(
    category_id: str,
    payload: CategoryUpdate,
    _admin: dict[str, Any] = Depends(require_admin),
    db: Database = Depends(get_db),
) -> CategoryResponse:
    """Update an existing menu category (admin only)."""
    return category_service.update_category(category_id, payload, db=db)


@router.delete("/{category_id}", status_code=status.HTTP_200_OK)
def delete_category(
    category_id: str,
    _admin: dict[str, Any] = Depends(require_admin),
    db: Database = Depends(get_db),
) -> dict[str, str]:
    """Delete an empty menu category (admin only)."""
    return category_service.delete_category(category_id, db=db)
