"""Customer & Admin REST routes for order cancellation requests."""

from typing import Any

from fastapi import APIRouter, Depends, Query, status
from pymongo.database import Database

from app.core.deps import get_current_user, get_db, require_admin
from app.models.cancellation import (
    CancellationDecisionRequest,
    CancellationRequestCreate,
    CancellationRequestResponse,
)
from app.services import cancellation_service
from app.utils.constants import CancellationRequestStatus

router = APIRouter()


@router.post(
    "/orders/{order_number}/cancellation-request",
    response_model=CancellationRequestResponse,
    status_code=status.HTTP_201_CREATED,
)
def submit_cancellation_request(
    order_number: str,
    payload: CancellationRequestCreate,
    current_user: dict[str, Any] = Depends(get_current_user),
    db: Database = Depends(get_db),
) -> CancellationRequestResponse:
    """Submit a customer cancellation request (never cancels directly)."""
    return cancellation_service.request_cancellation(
        order_number,
        payload,
        current_user=current_user,
        db=db,
    )


@router.get(
    "/orders/my/cancellations",
    response_model=list[CancellationRequestResponse],
    status_code=status.HTTP_200_OK,
)
def get_my_cancellations(
    current_user: dict[str, Any] = Depends(get_current_user),
    db: Database = Depends(get_db),
) -> list[CancellationRequestResponse]:
    """List cancellation requests submitted by the signed-in customer."""
    return cancellation_service.list_customer_cancellations(current_user, db=db)


@router.get(
    "/admin/cancellations",
    response_model=list[CancellationRequestResponse],
    status_code=status.HTTP_200_OK,
)
def list_admin_cancellations(
    req_status: CancellationRequestStatus | None = Query(default=None, alias="status"),
    _admin: dict[str, Any] = Depends(require_admin),
    db: Database = Depends(get_db),
) -> list[CancellationRequestResponse]:
    """List cancellation requests for admin review."""
    return cancellation_service.list_admin_cancellations(status_filter=req_status, db=db)


@router.patch(
    "/admin/cancellations/{request_id}/approve",
    response_model=CancellationRequestResponse,
    status_code=status.HTTP_200_OK,
)
def approve_cancellation(
    request_id: str,
    payload: CancellationDecisionRequest,
    admin_user: dict[str, Any] = Depends(require_admin),
    db: Database = Depends(get_db),
) -> CancellationRequestResponse:
    """Approve cancellation, mark order Cancelled, and restore stock exactly once (admin only)."""
    return cancellation_service.approve_cancellation(
        request_id,
        payload,
        admin_user=admin_user,
        db=db,
    )


@router.patch(
    "/admin/cancellations/{request_id}/reject",
    response_model=CancellationRequestResponse,
    status_code=status.HTTP_200_OK,
)
def reject_cancellation(
    request_id: str,
    payload: CancellationDecisionRequest,
    admin_user: dict[str, Any] = Depends(require_admin),
    db: Database = Depends(get_db),
) -> CancellationRequestResponse:
    """Reject a pending cancellation request while preserving original order status (admin only)."""
    return cancellation_service.reject_cancellation(
        request_id,
        payload,
        admin_user=admin_user,
        db=db,
    )
