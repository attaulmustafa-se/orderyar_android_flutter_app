"""Public & Admin REST routes for exclusive combo/bundle Deals."""

from typing import Any

from fastapi import APIRouter, Depends, status
from pymongo.database import Database

from app.core.deps import get_db, require_admin
from app.models.deal import DealCreate, DealResponse, DealUpdate
from app.services import deal_service

router = APIRouter()


@router.get("/deals", response_model=list[DealResponse])
def list_public_deals(db: Database = Depends(get_db)) -> list[DealResponse]:
    """Return active exclusive deals for the customer app."""
    return deal_service.list_deals(active_only=True, db=db)


@router.get("/admin/deals", response_model=list[DealResponse])
def list_admin_deals(
    _admin: dict[str, Any] = Depends(require_admin),
    db: Database = Depends(get_db),
) -> list[DealResponse]:
    """Return all exclusive deals (active and hidden) for Admin Web."""
    return deal_service.list_deals(active_only=False, db=db)


@router.post("/admin/deals", response_model=DealResponse, status_code=status.HTTP_201_CREATED)
def create_deal(
    payload: DealCreate,
    admin: dict[str, Any] = Depends(require_admin),
    db: Database = Depends(get_db),
) -> DealResponse:
    return deal_service.create_deal(payload, actor=admin, db=db)


@router.patch("/admin/deals/{deal_id}", response_model=DealResponse)
def update_deal(
    deal_id: str,
    payload: DealUpdate,
    admin: dict[str, Any] = Depends(require_admin),
    db: Database = Depends(get_db),
) -> DealResponse:
    return deal_service.update_deal(deal_id, payload, actor=admin, db=db)


@router.delete("/admin/deals/{deal_id}")
def delete_deal(
    deal_id: str,
    admin: dict[str, Any] = Depends(require_admin),
    db: Database = Depends(get_db),
) -> dict[str, str]:
    return deal_service.delete_deal(deal_id, actor=admin, db=db)
