"""Order placement, tracking, listing, and status transition REST routes."""

from typing import Any

from fastapi import APIRouter, Depends, Query, status
from pymongo.database import Database

from app.core.deps import get_current_user, get_db, require_admin
from app.models.order import (
    OrderCreateRequest,
    OrderResponse,
    OrderStatusUpdateRequest,
)
from app.services import order_service
from app.utils.constants import OrderStatus

router = APIRouter()


@router.post("", response_model=OrderResponse, status_code=status.HTTP_201_CREATED)
def create_order(
    payload: OrderCreateRequest,
    current_user: dict[str, Any] = Depends(get_current_user),
    db: Database = Depends(get_db),
) -> OrderResponse:
    """Place an order; prices and totals are strictly computed from MongoDB."""
    return order_service.create_order(payload, current_user=current_user, db=db)


@router.get("/my", response_model=list[OrderResponse], status_code=status.HTTP_200_OK)
def get_my_orders(
    limit: int = Query(default=50, ge=1, le=200),
    search: str | None = Query(default=None, max_length=100),
    current_user: dict[str, Any] = Depends(get_current_user),
    db: Database = Depends(get_db),
) -> list[OrderResponse]:
    """Return orders placed by the authenticated customer (filterable by order # or item name)."""
    return order_service.get_customer_orders(current_user, limit=limit, search=search, db=db)


@router.get("", response_model=list[OrderResponse], status_code=status.HTTP_200_OK)
def get_all_orders(
    order_status: OrderStatus | None = Query(default=None, alias="status"),
    limit: int = Query(default=100, ge=1, le=500),
    _admin: dict[str, Any] = Depends(require_admin),
    db: Database = Depends(get_db),
) -> list[OrderResponse]:
    """Return all restaurant orders with optional status filter (admin only)."""
    return order_service.get_all_orders(status_filter=order_status, limit=limit, db=db)


@router.get("/{order_ref}", response_model=OrderResponse, status_code=status.HTTP_200_OK)
def get_order(
    order_ref: str,
    current_user: dict[str, Any] = Depends(get_current_user),
    db: Database = Depends(get_db),
) -> OrderResponse:
    """Return a single order by MongoDB ID or order number (owner or admin only)."""
    return order_service.get_order_for_user(order_ref, current_user=current_user, db=db)


@router.patch("/{order_id}/status", response_model=OrderResponse, status_code=status.HTTP_200_OK)
def update_order_status(
    order_id: str,
    payload: OrderStatusUpdateRequest,
    _admin: dict[str, Any] = Depends(require_admin),
    db: Database = Depends(get_db),
) -> OrderResponse:
    """Update order status along Pending -> Preparing -> Ready -> Completed (admin only)."""
    return order_service.update_order_status(order_id, payload, db=db, actor=_admin)
