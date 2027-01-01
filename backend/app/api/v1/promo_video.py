"""Public & Admin REST routes for the single homepage promo video."""

from typing import Any

from fastapi import APIRouter, Depends, Response, status
from pymongo import ReturnDocument
from pymongo.database import Database

from app.core.deps import get_db, require_admin
from app.models.promo_video import PromoVideoResponse, PromoVideoUpsert
from app.services import audit_service
from app.utils.constants import CollectionName
from app.utils.exceptions import ValidationError
from app.utils.helpers import utc_now

router = APIRouter()
SINGLETON_KEY = "home_main_video"


def _to_response(doc: dict[str, Any]) -> PromoVideoResponse:
    return PromoVideoResponse(
        id=str(doc["_id"]),
        title=doc["title"],
        caption=doc.get("caption"),
        video_url=doc["video_url"],
        thumbnail_url=doc.get("thumbnail_url"),
        target_menu_item_id=doc.get("target_menu_item_id"),
        is_active=bool(doc.get("is_active", True)),
        updated_at=doc["updated_at"],
    )


@router.get("/promo-video", response_model=PromoVideoResponse | None)
def get_public_promo_video(response: Response, db: Database = Depends(get_db)) -> PromoVideoResponse | None:
    """Return the active homepage video (or null if hidden/unset)."""
    doc = db[CollectionName.PROMO_VIDEOS.value].find_one({"slot": SINGLETON_KEY, "is_active": True})
    if not doc:
        response.status_code = status.HTTP_200_OK
        return None
    return _to_response(doc)


@router.get("/admin/promo-video", response_model=PromoVideoResponse | None)
def get_admin_promo_video(
    _admin: dict[str, Any] = Depends(require_admin),
    db: Database = Depends(get_db),
) -> PromoVideoResponse | None:
    """Return the current homepage video regardless of active flag."""
    doc = db[CollectionName.PROMO_VIDEOS.value].find_one({"slot": SINGLETON_KEY})
    return _to_response(doc) if doc else None


@router.put("/admin/promo-video", response_model=PromoVideoResponse)
def upsert_promo_video(
    payload: PromoVideoUpsert,
    admin: dict[str, Any] = Depends(require_admin),
    db: Database = Depends(get_db),
) -> PromoVideoResponse:
    """Set or replace the single homepage video (strictly one active slot)."""
    url = payload.video_url.strip()
    if not (url.startswith("https://") or url.startswith("http://") or url.startswith("/uploads/")):
        raise ValidationError("Video URL must be a valid HTTP(S) link or uploaded path.")
    now = utc_now()
    doc = db[CollectionName.PROMO_VIDEOS.value].find_one_and_update(
        {"slot": SINGLETON_KEY},
        {
            "$set": {
                "slot": SINGLETON_KEY,
                "title": payload.title.strip(),
                "caption": payload.caption.strip() if payload.caption else None,
                "video_url": url,
                "thumbnail_url": payload.thumbnail_url.strip() if payload.thumbnail_url else None,
                "target_menu_item_id": payload.target_menu_item_id.strip() if payload.target_menu_item_id else None,
                "is_active": bool(payload.is_active),
                "updated_by": admin.get("email"),
                "updated_at": now,
            },
            "$setOnInsert": {"created_at": now},
        },
        upsert=True,
        return_document=ReturnDocument.AFTER,
    )
    audit_service.log_event(
        module="promo_video",
        action="promo_video.updated",
        summary=f"Updated homepage promo video '{payload.title.strip()}' (active={payload.is_active})",
        actor=admin,
        entity_type="promo_video",
        entity_id=SINGLETON_KEY,
        db=db,
    )
    assert doc is not None
    return _to_response(doc)


@router.delete("/admin/promo-video", status_code=status.HTTP_200_OK)
def delete_promo_video(
    admin: dict[str, Any] = Depends(require_admin),
    db: Database = Depends(get_db),
) -> dict[str, str]:
    db[CollectionName.PROMO_VIDEOS.value].delete_one({"slot": SINGLETON_KEY})
    audit_service.log_event(
        module="promo_video",
        action="promo_video.deleted",
        summary="Removed homepage promo video",
        actor=admin,
        entity_type="promo_video",
        entity_id=SINGLETON_KEY,
        db=db,
    )
    return {"message": "Homepage video removed."}
