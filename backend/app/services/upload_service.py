"""Secure menu image upload service with swappable storage abstraction.

Currently backed by local disk storage (`uploads/menu/`), easily replaceable
with Cloudinary or S3 by implementing `ImageStorageBackend`.
"""

from __future__ import annotations

from abc import ABC, abstractmethod
import io
from pathlib import Path
from typing import Any
import uuid

from fastapi import UploadFile
from PIL import Image, UnidentifiedImageError
from pymongo.database import Database

from app.core.config import settings
from app.models.upload import UploadedImageResponse
from app.repositories import upload_repo
from app.services import audit_service
from app.utils.exceptions import NotFoundError, ValidationError

ALLOWED_MIME_TO_EXT: dict[str, str] = {
    "image/jpeg": ".jpg",
    "image/jpg": ".jpg",
    "image/png": ".png",
    "image/webp": ".webp",
}
ALLOWED_EXTENSIONS = {".jpg", ".jpeg", ".png", ".webp"}
PIL_FORMAT_TO_MIME: dict[str, str] = {
    "JPEG": "image/jpeg",
    "PNG": "image/png",
    "WEBP": "image/webp",
}


class ImageStorageBackend(ABC):
    """Abstract storage interface so local disk can later swap to Cloudinary/S3."""

    name: str = "abstract"

    @abstractmethod
    def save(self, filename: str, data: bytes) -> str:
        """Persist image bytes and return public/relative URL path."""

    @abstractmethod
    def delete(self, filename: str) -> None:
        """Delete stored image if present."""


class LocalDiskStorageBackend(ImageStorageBackend):
    """Safe local disk storage with path traversal guards."""

    name = "local"

    def __init__(self, base_dir: Path | None = None) -> None:
        self.base_dir = (base_dir or (Path(settings.upload_dir) / "menu")).resolve()
        self.base_dir.mkdir(parents=True, exist_ok=True)

    def _safe_path(self, filename: str) -> Path:
        clean_name = Path(filename).name
        target = (self.base_dir / clean_name).resolve()
        if target.parent != self.base_dir:
            raise ValidationError("Invalid file path.")
        return target

    def save(self, filename: str, data: bytes) -> str:
        target = self._safe_path(filename)
        target.write_bytes(data)
        return f"/uploads/menu/{target.name}"

    def delete(self, filename: str) -> None:
        target = self._safe_path(filename)
        if target.exists() and target.is_file():
            target.unlink()


class CloudinaryStorageBackend(ImageStorageBackend):
    """Cloudinary cloud storage backend (auto-enabled when CLOUDINARY_* env vars are set)."""

    name = "cloudinary"

    def __init__(self, resource_type: str = "image", subfolder: str = "menu") -> None:
        self.resource_type = resource_type
        self.folder = f"{settings.cloudinary_folder.strip('/')}/{subfolder}".strip("/")

    def _configure(self):
        import cloudinary
        import cloudinary.uploader

        def _clean(val: str) -> str:
            return (val or "").strip().strip('"').strip("'").strip()

        cloudinary.config(
            cloud_name=_clean(settings.cloudinary_cloud_name),
            api_key=_clean(settings.cloudinary_api_key),
            api_secret=_clean(settings.cloudinary_api_secret),
            secure=True,
        )
        return cloudinary.uploader

    def _public_id(self, filename: str) -> str:
        # Cloudinary keeps extensions inside public_id for `raw` assets (.glb/.gltf).
        part = filename if self.resource_type == "raw" else Path(filename).stem
        return f"{self.folder}/{part}" if self.folder else part

    def save(self, filename: str, data: bytes) -> str:
        uploader = self._configure()
        stream = io.BytesIO(data)
        stream.name = filename
        try:
            result = uploader.upload(
                stream,
                public_id=self._public_id(filename),
                resource_type=self.resource_type,
                overwrite=True,
                unique_filename=False,
            )
        except Exception as exc:
            err_name = type(exc).__name__
            detail = str(exc).strip()
            if err_name == "AuthorizationRequired":
                raise ValidationError(
                    "Cloudinary authentication failed (AuthorizationRequired). "
                    "Check CLOUDINARY_CLOUD_NAME, CLOUDINARY_API_KEY, and CLOUDINARY_API_SECRET in Railway Variables and redeploy."
                ) from exc
            if "file size too large" in detail.lower():
                mb = len(data) / (1024 * 1024)
                raise ValidationError(
                    f"File is {mb:.1f} MB — Cloudinary's free plan limits uploads to 10 MB max. "
                    "Please compress the .glb model under 10 MB or paste a direct HTTPS URL."
                ) from exc
            suffix = f" ({detail[:220]})" if detail else ""
            raise ValidationError(f"Cloudinary upload failed: {err_name}{suffix}") from exc
        url = result.get("secure_url") or result.get("url")
        if not url:
            raise ValidationError("Cloudinary upload did not return a secure URL.")
        return str(url)

    def delete(self, filename: str) -> None:
        uploader = self._configure()
        uploader.destroy(self._public_id(filename), resource_type=self.resource_type)


_default_storage = LocalDiskStorageBackend()


def get_storage_backend() -> ImageStorageBackend:
    if settings.cloudinary_enabled:
        return CloudinaryStorageBackend(resource_type="image", subfolder="menu")
    return _default_storage


def get_model_storage_backend() -> ImageStorageBackend | None:
    if settings.cloudinary_enabled:
        return CloudinaryStorageBackend(resource_type="raw", subfolder="models")
    return None


def _to_response(doc: dict[str, Any], base_url: str = "") -> UploadedImageResponse:
    raw_url = doc["image_url"]
    full_url = (
        f"{base_url.rstrip('/')}{raw_url}"
        if (base_url and raw_url.startswith("/"))
        else raw_url
    )
    return UploadedImageResponse(
        id=str(doc["_id"]),
        filename=doc["filename"],
        original_filename=doc["original_filename"],
        mime_type=doc["mime_type"],
        size_bytes=int(doc["size_bytes"]),
        width=doc.get("width"),
        height=doc.get("height"),
        image_url=full_url,
        storage_backend=doc.get("storage_backend", "local"),
        created_at=doc["created_at"],
    )


async def upload_menu_image(
    file: UploadFile,
    *,
    admin_user: dict[str, Any],
    request_base_url: str = "",
    db: Database | None = None,
    storage: ImageStorageBackend | None = None,
) -> UploadedImageResponse:
    """Validate MIME, extension, magic bytes, and size, then store safely."""
    original_name = Path(file.filename or "image").name
    ext = Path(original_name).suffix.lower()
    if ext not in ALLOWED_EXTENSIONS:
        raise ValidationError("Only JPG, JPEG, PNG, and WebP images are allowed.")

    declared_mime = (file.content_type or "").lower().strip()
    if declared_mime and declared_mime not in ALLOWED_MIME_TO_EXT:
        raise ValidationError("Unsupported image MIME type. Use JPG, PNG, or WebP.")

    data = await file.read()
    if not data:
        raise ValidationError("Uploaded file is empty.")
    if len(data) > settings.max_upload_size_bytes:
        limit_mb = settings.max_upload_size_bytes / (1024 * 1024)
        raise ValidationError(f"Image exceeds the maximum allowed size of {limit_mb:.0f} MB.")

    # Verify true image bytes via Pillow (defeats spoofed extensions/MIME types)
    try:
        with Image.open(io.BytesIO(data)) as img:
            img.verify()
        with Image.open(io.BytesIO(data)) as img:
            fmt = (img.format or "").upper()
            width, height = img.size
    except (UnidentifiedImageError, OSError, SyntaxError) as exc:
        raise ValidationError("The uploaded file is not a valid image.") from exc

    verified_mime = PIL_FORMAT_TO_MIME.get(fmt)
    if verified_mime is None:
        raise ValidationError("Only JPG, JPEG, PNG, and WebP images are supported.")

    canonical_ext = ALLOWED_MIME_TO_EXT[verified_mime]
    unique_filename = f"{uuid.uuid4().hex}{canonical_ext}"
    backend = storage or get_storage_backend()
    relative_url = backend.save(unique_filename, data)

    doc = upload_repo.create_image_record(
        filename=unique_filename,
        original_filename=original_name[:180],
        mime_type=verified_mime,
        size_bytes=len(data),
        width=width,
        height=height,
        image_url=relative_url,
        storage_backend=backend.name,
        uploaded_by=admin_user.get("_id"),
        db=db,
    )
    effective_base = settings.public_base_url or request_base_url
    audit_service.log_event(
        module="uploads",
        action="upload.image_added",
        summary=f"Uploaded menu image '{original_name[:80]}' ({backend.name})",
        actor=admin_user,
        entity_type="upload",
        entity_id=str(doc["_id"]),
        details={"storage": backend.name, "size_bytes": len(data)},
        db=db,
    )
    return _to_response(doc, base_url=effective_base)


def delete_menu_image(
    image_id: str,
    *,
    db: Database | None = None,
    storage: ImageStorageBackend | None = None,
    actor: dict[str, Any] | None = None,
) -> dict[str, str]:
    deleted = upload_repo.delete_by_id(image_id, db=db)
    if deleted is None:
        raise NotFoundError(f"Uploaded image '{image_id}' not found.")
    backend = storage or get_storage_backend()
    backend.delete(deleted["filename"])
    audit_service.log_event(
        module="uploads",
        action="upload.image_deleted",
        summary=f"Deleted menu image '{deleted.get('original_filename', deleted['filename'])}'",
        actor=actor,
        entity_type="upload",
        entity_id=str(deleted["_id"]),
        db=db,
    )
    return {"message": f"Image '{deleted['filename']}' deleted.", "id": str(deleted["_id"])}


# ---------------------------------------------------------------------------
# Optional 3D / AR Dish Model Uploads (.glb / .gltf, max 10 MB on Cloudinary free tier)
# ---------------------------------------------------------------------------

ALLOWED_MODEL_EXTENSIONS = {".glb", ".gltf"}
MAX_MODEL_SIZE_BYTES = 15 * 1024 * 1024
CLOUDINARY_FREE_MAX_RAW_BYTES = 10 * 1024 * 1024


async def upload_menu_model(
    file: UploadFile,
    *,
    admin_user: dict[str, Any],
    request_base_url: str = "",
    db: Database | None = None,
) -> UploadedImageResponse:
    """Validate and store an optional GLB/GLTF 3D dish model for AR viewing."""
    import json

    original_name = Path(file.filename or "model.glb").name
    ext = Path(original_name).suffix.lower()
    if ext not in ALLOWED_MODEL_EXTENSIONS:
        raise ValidationError("Only .glb and .gltf 3D model files are allowed.")

    data = await file.read()
    if not data:
        raise ValidationError("Uploaded 3D model file is empty.")
    if len(data) > MAX_MODEL_SIZE_BYTES:
        raise ValidationError("3D model exceeds the maximum allowed size of 15 MB.")

    if ext == ".glb":
        # Official glTF binary magic header: ASCII "glTF" (0x46546C67)
        if len(data) < 12 or data[:4] != b"glTF":
            raise ValidationError("Invalid GLB file header.")
        mime_type = "model/gltf-binary"
    else:
        try:
            parsed = json.loads(data.decode("utf-8"))
            if not isinstance(parsed, dict) or "asset" not in parsed:
                raise ValueError("Missing glTF asset header.")
        except Exception as exc:
            raise ValidationError("Invalid GLTF JSON file.") from exc
        mime_type = "model/gltf+json"

    unique_filename = f"{uuid.uuid4().hex}{ext}"
    cloud_models = get_model_storage_backend()
    if cloud_models is not None:
        if len(data) > CLOUDINARY_FREE_MAX_RAW_BYTES:
            mb = len(data) / (1024 * 1024)
            raise ValidationError(
                f"This 3D model is {mb:.1f} MB, which exceeds Cloudinary Free Tier's 10 MB limit. "
                "Please use a .glb model under 10 MB (e.g., compressed with gltf.report) or paste a direct HTTPS URL."
            )
        relative_url = cloud_models.save(unique_filename, data)
        backend_name = cloud_models.name
    else:
        models_dir = (Path(settings.upload_dir) / "models").resolve()
        models_dir.mkdir(parents=True, exist_ok=True)
        target = (models_dir / unique_filename).resolve()
        if target.parent != models_dir:
            raise ValidationError("Invalid file path.")
        target.write_bytes(data)
        relative_url = f"/uploads/models/{unique_filename}"
        backend_name = "local_models"

    doc = upload_repo.create_image_record(
        filename=unique_filename,
        original_filename=original_name[:180],
        mime_type=mime_type,
        size_bytes=len(data),
        width=None,
        height=None,
        image_url=relative_url,
        storage_backend=backend_name,
        uploaded_by=admin_user.get("_id"),
        db=db,
    )
    effective_base = settings.public_base_url or request_base_url
    audit_service.log_event(
        module="uploads",
        action="upload.model_added",
        summary=f"Uploaded 3D/AR model '{original_name[:80]}' ({backend_name})",
        actor=admin_user,
        entity_type="upload_model",
        entity_id=str(doc["_id"]),
        details={"storage": backend_name, "size_bytes": len(data)},
        db=db,
    )
    return _to_response(doc, base_url=effective_base)


def delete_menu_model(
    model_id: str,
    *,
    db: Database | None = None,
    actor: dict[str, Any] | None = None,
) -> dict[str, str]:
    deleted = upload_repo.delete_by_id(model_id, db=db)
    if deleted is None:
        raise NotFoundError(f"Uploaded 3D model '{model_id}' not found.")
    if deleted.get("storage_backend") == "cloudinary":
        CloudinaryStorageBackend(resource_type="raw", subfolder="models").delete(deleted["filename"])
    else:
        models_dir = (Path(settings.upload_dir) / "models").resolve()
        target = (models_dir / Path(deleted["filename"]).name).resolve()
        if target.parent == models_dir and target.exists() and target.is_file():
            target.unlink()
    audit_service.log_event(
        module="uploads",
        action="upload.model_deleted",
        summary=f"Deleted 3D/AR model '{deleted.get('original_filename', deleted['filename'])}'",
        actor=actor,
        entity_type="upload_model",
        entity_id=str(deleted["_id"]),
        db=db,
    )
    return {"message": f"3D model '{deleted['filename']}' deleted.", "id": str(deleted["_id"])}


ALLOWED_VIDEO_EXTENSIONS = {".mp4", ".webm", ".mov"}
MAX_VIDEO_SIZE_BYTES = 10 * 1024 * 1024


async def upload_promo_video(
    file: UploadFile,
    *,
    admin_user: dict[str, Any],
    request_base_url: str = "",
    db: Database | None = None,
) -> dict[str, Any]:
    """Validate and store a homepage promo video (Cloudinary video resource or local disk)."""
    original_name = Path(file.filename or "promo.mp4").name
    ext = Path(original_name).suffix.lower()
    if ext not in ALLOWED_VIDEO_EXTENSIONS:
        raise ValidationError("Only .mp4, .webm, and .mov videos are supported.")
    data = await file.read()
    if not data:
        raise ValidationError("Uploaded video file is empty.")
    if len(data) > MAX_VIDEO_SIZE_BYTES:
        mb = len(data) / (1024 * 1024)
        raise ValidationError(
            f"Video is {mb:.1f} MB (max 10 MB for fast mobile streaming & Cloudinary free plan). "
            "Compress it or paste a direct HTTPS MP4 URL."
        )
    unique_filename = f"{uuid.uuid4().hex}{ext}"
    if settings.cloudinary_enabled:
        backend = CloudinaryStorageBackend(resource_type="video", subfolder="videos")
        url = backend.save(unique_filename, data)
        storage_name = "cloudinary"
    else:
        vid_dir = (Path(settings.upload_dir) / "videos").resolve()
        vid_dir.mkdir(parents=True, exist_ok=True)
        target = (vid_dir / unique_filename).resolve()
        target.write_bytes(data)
        base = (settings.public_base_url or request_base_url).rstrip("/")
        url = f"{base}/uploads/videos/{unique_filename}" if base else f"/uploads/videos/{unique_filename}"
        storage_name = "local_videos"
    audit_service.log_event(
        module="uploads",
        action="upload.video_added",
        summary=f"Uploaded homepage promo video '{original_name[:80]}' ({storage_name})",
        actor=admin_user,
        entity_type="upload_video",
        entity_id=unique_filename,
        details={"storage": storage_name, "size_bytes": len(data)},
        db=db,
    )
    return {
        "video_url": url,
        "filename": unique_filename,
        "size_bytes": len(data),
        "storage_backend": storage_name,
    }

