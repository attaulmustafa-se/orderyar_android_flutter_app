"""Pydantic schemas for secure restaurant & table QR codes."""

from datetime import datetime
from typing import Literal, Optional

from pydantic import BaseModel, Field


class QRGenerateRequest(BaseModel):
    """Admin payload for generating a restaurant or table QR code."""

    qr_type: Literal["restaurant", "table"] = "table"
    table_number: Optional[str] = Field(default=None, min_length=1, max_length=20)
    label: Optional[str] = Field(default=None, min_length=1, max_length=80)
    expires_at: Optional[datetime] = None


class QRResolveRequest(BaseModel):
    """Customer payload when scanning a QR code token or URI payload."""

    qr_payload: str = Field(..., min_length=4, max_length=300)


class QRCodeResponse(BaseModel):
    """Public-safe serialized QR record (never exposes sensitive internal IDs or JWTs)."""

    id: str
    token: str
    qr_type: Literal["restaurant", "table"]
    restaurant_key: str
    restaurant_name: str
    table_number: Optional[str] = None
    label: str
    qr_payload: str
    image_url: str
    is_active: bool
    scan_count: int = 0
    expires_at: Optional[datetime] = None
    created_at: datetime
    updated_at: datetime


class QRResolveResponse(BaseModel):
    """Response returned when a customer scans a valid QR code."""

    valid: bool
    token: str
    qr_type: Literal["restaurant", "table"]
    restaurant_key: str
    restaurant_name: str
    table_number: Optional[str] = None
    label: str
    suggested_order_type: Literal["dine_in", "takeaway", "delivery"]
    requires_table_confirmation: bool = False
