"""Pydantic schemas for local menu image upload metadata."""

from datetime import datetime
from typing import Optional

from pydantic import BaseModel


class UploadedImageResponse(BaseModel):
    """Metadata returned after securely uploading a menu item image."""

    id: str
    filename: str
    original_filename: str
    mime_type: str
    size_bytes: int
    width: Optional[int] = None
    height: Optional[int] = None
    image_url: str
    storage_backend: str = "local"
    created_at: datetime
