"""Public & Admin endpoints for home screen Hero Banners / Promotional Posters."""

from typing import Any

from fastapi import APIRouter, Depends, status
from pymongo.database import Database

from app.core.deps import get_db, require_admin
from app.models.banner import HeroBannerCreate, HeroBannerResponse, HeroBannerUpdate
from app.services import banner_service

router = APIRouter()


@router.get("/banners", response_model=list[HeroBannerResponse])
def list_public_banners(db: Database = Depends(get_db)) -> list[HeroBannerResponse]:
    """Return active hero banner posters ordered for the customer Home screen."""
    return banner_service.list_banners(active_only=True, db=db)


@router.get("/admin/banners", response_model=list[HeroBannerResponse])
def list_admin_banners(
    _admin: dict[str, Any] = Depends(require_admin),
    db: Database = Depends(get_db),
) -> list[HeroBannerResponse]:
    """Return all hero banners (active and hidden) for Admin Web management."""
    return banner_service.list_banners(active_only=False, db=db)


@router.post(
    "/admin/banners",
    response_model=HeroBannerResponse,
    status_code=status.HTTP_201_CREATED,
)
def create_banner(
    payload: HeroBannerCreate,
    admin: dict[str, Any] = Depends(require_admin),
    db: Database = Depends(get_db),
) -> HeroBannerResponse:
    return banner_service.create_banner(payload, actor=admin, db=db)


@router.patch("/admin/banners/{banner_id}", response_model=HeroBannerResponse)
def update_banner(
    banner_id: str,
    payload: HeroBannerUpdate,
    admin: dict[str, Any] = Depends(require_admin),
    db: Database = Depends(get_db),
) -> HeroBannerResponse:
    return banner_service.update_banner(banner_id, payload, actor=admin, db=db)


@router.delete("/admin/banners/{banner_id}")
def delete_banner(
    banner_id: str,
    admin: dict[str, Any] = Depends(require_admin),
    db: Database = Depends(get_db),
) -> dict[str, str]:
    return banner_service.delete_banner(banner_id, actor=admin, db=db)
