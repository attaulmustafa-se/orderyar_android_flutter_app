"""Admin-only secure local menu image upload endpoints."""

from typing import Any

from fastapi import APIRouter, Depends, File, Request, UploadFile, status
from pymongo.database import Database

from app.core.deps import get_db, require_admin
from app.models.upload import UploadedImageResponse
from app.services import upload_service

router = APIRouter()


@router.post(
    "/admin/uploads/menu-image",
    response_model=UploadedImageResponse,
    status_code=status.HTTP_201_CREATED,
)
async def upload_menu_image(
    request: Request,
    file: UploadFile = File(...),
    admin_user: dict[str, Any] = Depends(require_admin),
    db: Database = Depends(get_db),
) -> UploadedImageResponse:
    """Validate and upload a menu item image (JPG/JPEG/PNG/WebP, admin only)."""
    base_url = str(request.base_url).rstrip("/")
    return await upload_service.upload_menu_image(
        file,
        admin_user=admin_user,
        request_base_url=base_url,
        db=db,
    )


@router.delete("/admin/uploads/menu-image/{image_id}", status_code=status.HTTP_200_OK)
def delete_menu_image(
    image_id: str,
    _admin: dict[str, Any] = Depends(require_admin),
    db: Database = Depends(get_db),
) -> dict[str, str]:
    """Delete an uploaded menu image record and its local file (admin only)."""
    return upload_service.delete_menu_image(image_id, db=db, actor=_admin)


@router.post(
    "/admin/uploads/menu-model",
    response_model=UploadedImageResponse,
    status_code=status.HTTP_201_CREATED,
)
async def upload_menu_model(
    request: Request,
    file: UploadFile = File(...),
    admin_user: dict[str, Any] = Depends(require_admin),
    db: Database = Depends(get_db),
) -> UploadedImageResponse:
    """Validate and upload an optional .glb/.gltf 3D dish model for AR view (admin only)."""
    base_url = str(request.base_url).rstrip("/")
    return await upload_service.upload_menu_model(
        file,
        admin_user=admin_user,
        request_base_url=base_url,
        db=db,
    )


@router.delete("/admin/uploads/menu-model/{model_id}", status_code=status.HTTP_200_OK)
def delete_menu_model(
    model_id: str,
    _admin: dict[str, Any] = Depends(require_admin),
    db: Database = Depends(get_db),
) -> dict[str, str]:
    """Delete an uploaded 3D dish model record and its local file (admin only)."""
    return upload_service.delete_menu_model(model_id, db=db, actor=_admin)


@router.post("/admin/uploads/promo-video", status_code=status.HTTP_201_CREATED)
async def upload_promo_video(
    request: Request,
    file: UploadFile = File(...),
    admin_user: dict[str, Any] = Depends(require_admin),
    db: Database = Depends(get_db),
) -> dict[str, Any]:
    """Validate and upload a homepage promo video (MP4/WebM, max 10 MB on Cloudinary free tier)."""
    base_url = str(request.base_url).rstrip("/")
    return await upload_service.upload_promo_video(
        file,
        admin_user=admin_user,
        request_base_url=base_url,
        db=db,
    )
