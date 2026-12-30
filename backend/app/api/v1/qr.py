"""Admin & Customer REST routes for secure QR code ordering."""

from typing import Any

from fastapi import APIRouter, Depends, Response, status
from pymongo.database import Database

from app.core.deps import get_db, require_admin
from app.models.qr import QRCodeResponse, QRGenerateRequest, QRResolveRequest, QRResolveResponse
from app.services import qr_service

router = APIRouter()


@router.post("/admin/qr/generate", response_model=QRCodeResponse, status_code=status.HTTP_201_CREATED)
def generate_qr(
    payload: QRGenerateRequest,
    _admin: dict[str, Any] = Depends(require_admin),
    db: Database = Depends(get_db),
) -> QRCodeResponse:
    """Generate a secure opaque restaurant or table QR code (admin only)."""
    return qr_service.generate_qr_code(payload, db=db, actor=_admin)


@router.get("/admin/qr", response_model=list[QRCodeResponse], status_code=status.HTTP_200_OK)
def list_qr_codes(
    _admin: dict[str, Any] = Depends(require_admin),
    db: Database = Depends(get_db),
) -> list[QRCodeResponse]:
    """List all generated QR codes (admin only)."""
    return qr_service.list_qr_codes(db=db)


@router.patch("/admin/qr/{qr_id}/deactivate", response_model=QRCodeResponse, status_code=status.HTTP_200_OK)
def deactivate_qr(
    qr_id: str,
    _admin: dict[str, Any] = Depends(require_admin),
    db: Database = Depends(get_db),
) -> QRCodeResponse:
    """Deactivate a QR code so future scans are rejected (admin only)."""
    return qr_service.deactivate_qr_code(qr_id, db=db, actor=_admin)


@router.get("/qr/{token}/image", status_code=status.HTTP_200_OK)
def get_qr_image(
    token: str,
    db: Database = Depends(get_db),
) -> Response:
    """Serve printable PNG image for an opaque QR token (no sensitive data exposed)."""
    png_bytes = qr_service.render_qr_png_bytes(token, db=db)
    return Response(content=png_bytes, media_type="image/png")


@router.post("/qr/resolve", response_model=QRResolveResponse, status_code=status.HTTP_200_OK)
def resolve_qr(
    payload: QRResolveRequest,
    db: Database = Depends(get_db),
) -> QRResolveResponse:
    """Validate a scanned QR code token and return restaurant/table details."""
    return qr_service.resolve_qr_payload(payload.qr_payload, increment_scan=True, db=db)
