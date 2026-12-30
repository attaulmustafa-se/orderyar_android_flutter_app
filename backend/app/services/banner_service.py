"""Business logic for admin-managed promotional Hero Banners."""

from __future__ import annotations

from typing import Any

from pymongo.database import Database

from app.models.banner import HeroBannerCreate, HeroBannerResponse, HeroBannerUpdate
from app.repositories import banner_repo
from app.services import audit_service


def _clean_opt(val: str | None) -> str | None:
    if val is None:
        return None
    stripped = val.strip()
    return stripped if stripped else None


def to_banner_response(doc: dict[str, Any]) -> HeroBannerResponse:
    return HeroBannerResponse(
        id=str(doc["_id"]),
        title=doc.get("title"),
        subtitle=doc.get("subtitle"),
        badge_text=doc.get("badge_text"),
        cta_label=doc.get("cta_label"),
        image_url=doc["image_url"],
        image_id=str(doc["image_id"]) if doc.get("image_id") else None,
        target_route=doc.get("target_route") or "/menu",
        target_menu_item_id=doc.get("target_menu_item_id"),
        display_order=int(doc.get("display_order", 0)),
        hide_text_overlay=bool(doc.get("hide_text_overlay", False)),
        is_active=bool(doc.get("is_active", True)),
        created_at=doc["created_at"],
        updated_at=doc["updated_at"],
    )


def list_banners(*, active_only: bool = True, db: Database | None = None) -> list[HeroBannerResponse]:
    docs = banner_repo.list_banners(active_only=active_only, db=db)
    return [to_banner_response(d) for d in docs]


def create_banner(
    payload: HeroBannerCreate,
    *,
    actor: dict[str, Any] | None = None,
    db: Database | None = None,
) -> HeroBannerResponse:
    doc = banner_repo.create_banner(
        {
            "title": _clean_opt(payload.title),
            "subtitle": _clean_opt(payload.subtitle),
            "badge_text": _clean_opt(payload.badge_text),
            "cta_label": _clean_opt(payload.cta_label),
            "image_url": payload.image_url.strip(),
            "image_id": payload.image_id,
            "target_route": _clean_opt(payload.target_route) or "/menu",
            "target_menu_item_id": _clean_opt(payload.target_menu_item_id),
            "display_order": payload.display_order,
            "hide_text_overlay": payload.hide_text_overlay,
            "is_active": payload.is_active,
        },
        db=db,
    )
    label = doc.get("title") or "Untitled poster"
    audit_service.log_event(
        module="banners",
        action="banner.created",
        summary=f"Added hero banner poster '{label}'",
        actor=actor,
        entity_type="hero_banner",
        entity_id=str(doc["_id"]),
        db=db,
    )
    return to_banner_response(doc)


def update_banner(
    banner_id: str,
    payload: HeroBannerUpdate,
    *,
    actor: dict[str, Any] | None = None,
    db: Database | None = None,
) -> HeroBannerResponse:
    updates = payload.model_dump(exclude_unset=True)
    updated = banner_repo.update_banner(banner_id, updates, db=db)
    label = updated.get("title") or "Untitled poster"
    audit_service.log_event(
        module="banners",
        action="banner.updated",
        summary=f"Updated hero banner poster '{label}'",
        actor=actor,
        entity_type="hero_banner",
        entity_id=str(updated["_id"]),
        details={"changed_fields": sorted(updates.keys())},
        db=db,
    )
    return to_banner_response(updated)


def delete_banner(
    banner_id: str,
    *,
    actor: dict[str, Any] | None = None,
    db: Database | None = None,
) -> dict[str, str]:
    deleted = banner_repo.delete_banner(banner_id, db=db)
    label = deleted.get("title") or "Untitled poster"
    audit_service.log_event(
        module="banners",
        action="banner.deleted",
        summary=f"Deleted hero banner poster '{label}'",
        actor=actor,
        entity_type="hero_banner",
        entity_id=str(deleted["_id"]),
        db=db,
    )
    return {"message": f"Banner '{label}' deleted.", "id": str(deleted["_id"])}
