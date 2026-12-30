"""Secure restaurant & table QR code generation, PNG rendering, and validation."""

from __future__ import annotations

from datetime import datetime, timezone
import io
import secrets
from typing import Any

import qrcode
from pymongo.database import Database

from app.core.config import settings
from app.models.qr import QRCodeResponse, QRGenerateRequest, QRResolveResponse
from app.repositories import qr_repo, subscription_repo
from app.services import audit_service
from app.utils.constants import DEFAULT_RESTAURANT_KEY, DEFAULT_RESTAURANT_NAME
from app.utils.exceptions import NotFoundError, ValidationError
from app.utils.helpers import utc_now

QR_URI_PREFIX = "orderyar://qr/"


def _as_utc(dt: datetime | None) -> datetime | None:
    if dt is None:
        return None
    if dt.tzinfo is None:
        return dt.replace(tzinfo=timezone.utc)
    return dt.astimezone(timezone.utc)


def extract_token_from_payload(raw_payload: str) -> str:
    """Accept either opaque token directly or `orderyar://qr/<token>` URI."""
    cleaned = raw_payload.strip()
    if cleaned.startswith(QR_URI_PREFIX):
        cleaned = cleaned[len(QR_URI_PREFIX):].strip()
    if "/" in cleaned:
        # Also tolerate URLs like https://.../qr/<token>
        cleaned = cleaned.rstrip("/").split("/")[-1].strip()
    if not cleaned or len(cleaned) < 8:
        raise ValidationError("Invalid QR code format.")
    return cleaned


def _to_response(doc: dict[str, Any]) -> QRCodeResponse:
    token = doc["token"]
    return QRCodeResponse(
        id=str(doc["_id"]),
        token=token,
        qr_type=doc["qr_type"],
        restaurant_key=doc["restaurant_key"],
        restaurant_name=doc["restaurant_name"],
        table_number=doc.get("table_number"),
        label=doc["label"],
        qr_payload=f"{QR_URI_PREFIX}{token}",
        image_url=f"{settings.api_v1_prefix}/qr/{token}/image",
        is_active=bool(doc.get("is_active", False)),
        scan_count=int(doc.get("scan_count", 0)),
        expires_at=doc.get("expires_at"),
        created_at=doc["created_at"],
        updated_at=doc["updated_at"],
    )


def generate_qr_code(
    payload: QRGenerateRequest,
    db: Database | None = None,
    actor: dict[str, Any] | None = None,
) -> QRCodeResponse:
    if payload.qr_type == "table" and not (payload.table_number and payload.table_number.strip()):
        raise ValidationError("Table number is required for table QR codes.")

    sub = subscription_repo.get_subscription(DEFAULT_RESTAURANT_KEY, db=db)
    restaurant_name = sub["restaurant_name"] if sub else DEFAULT_RESTAURANT_NAME

    # Opaque cryptographic token — never exposes MongoDB ObjectIds or JWTs
    token = f"oyqr_{secrets.token_urlsafe(16)}"
    table_num = payload.table_number.strip() if (payload.qr_type == "table" and payload.table_number) else None
    label = (
        payload.label.strip()
        if payload.label
        else (f"Table {table_num}" if table_num else "Main Restaurant Menu")
    )

    doc = qr_repo.create_qr(
        token=token,
        qr_type=payload.qr_type,
        restaurant_key=DEFAULT_RESTAURANT_KEY,
        restaurant_name=restaurant_name,
        table_number=table_num,
        label=label,
        expires_at=_as_utc(payload.expires_at),
        db=db,
    )
    audit_service.log_event(
        module="qr",
        action="qr.generated",
        summary=f"Generated {payload.qr_type} QR code '{label}'",
        actor=actor,
        entity_type="qr_code",
        entity_id=str(doc["_id"]),
        details={"qr_type": payload.qr_type, "table_number": table_num},
        db=db,
    )
    return _to_response(doc)


def list_qr_codes(db: Database | None = None) -> list[QRCodeResponse]:
    return [_to_response(d) for d in qr_repo.list_qr_codes(db=db)]


def deactivate_qr_code(
    qr_id: str,
    db: Database | None = None,
    actor: dict[str, Any] | None = None,
) -> QRCodeResponse:
    doc = qr_repo.deactivate_qr(qr_id, db=db)
    audit_service.log_event(
        module="qr",
        action="qr.deactivated",
        summary=f"Deactivated QR code '{doc.get('label', qr_id)}'",
        actor=actor,
        entity_type="qr_code",
        entity_id=str(doc["_id"]),
        db=db,
    )
    return _to_response(doc)


def resolve_qr_payload(raw_payload: str, *, increment_scan: bool = True, db: Database | None = None) -> QRResolveResponse:
    token = extract_token_from_payload(raw_payload)
    doc = qr_repo.get_by_token(token, db=db)
    if doc is None:
        raise NotFoundError("QR code not recognized.")
    if not doc.get("is_active", False):
        raise ValidationError("This QR code has been deactivated.")
    expires = _as_utc(doc.get("expires_at"))
    if expires and utc_now() > expires:
        raise ValidationError("This QR code has expired.")

    if increment_scan:
        qr_repo.increment_scan_count(doc["_id"], db=db)

    is_table = doc["qr_type"] == "table" and bool(doc.get("table_number"))
    return QRResolveResponse(
        valid=True,
        token=doc["token"],
        qr_type=doc["qr_type"],
        restaurant_key=doc["restaurant_key"],
        restaurant_name=doc["restaurant_name"],
        table_number=doc.get("table_number"),
        label=doc["label"],
        suggested_order_type="dine_in" if is_table else "takeaway",
        requires_table_confirmation=is_table,
    )


def render_qr_png_bytes(token: str, db: Database | None = None) -> bytes:
    """Render a crisp printable PNG QR code for the opaque token payload."""
    doc = qr_repo.get_by_token(token, db=db)
    if doc is None:
        raise NotFoundError("QR code not found.")
    qr = qrcode.QRCode(
        version=None,
        error_correction=qrcode.constants.ERROR_CORRECT_H,
        box_size=10,
        border=3,
    )
    qr.add_data(f"{QR_URI_PREFIX}{doc['token']}")
    qr.make(fit=True)
    img = qr.make_image(fill_color="#1F1A17", back_color="#FFFFFF")
    buf = io.BytesIO()
    img.save(buf, format="PNG")
    return buf.getvalue()
