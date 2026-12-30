"""Business logic for exclusive combo/bundle Deals with backend-verified original prices."""

from __future__ import annotations

from typing import Any

from pymongo.database import Database

from app.models.deal import DealCreate, DealItemEntry, DealResponse, DealUpdate
from app.repositories import deal_repo, menu_repo
from app.services import audit_service
from app.utils.exceptions import NotFoundError


def _resolve_deal_items(
    entries: list[DealItemEntry],
    db: Database | None = None,
) -> tuple[list[dict[str, Any]], float, str | None]:
    resolved: list[dict[str, Any]] = []
    original_total = 0.0
    fallback_image: str | None = None
    for entry in entries:
        item = menu_repo.get_menu_item_by_id(entry.menu_item_id, db=db)
        if item is None:
            raise NotFoundError(f"Menu item '{entry.menu_item_id}' not found.")
        qty = int(entry.quantity)
        unit_price = float(item.get("price", 0.0))
        original_total += unit_price * qty
        if not fallback_image and item.get("image_url"):
            fallback_image = str(item["image_url"])
        resolved.append(
            {
                "menu_item_id": str(item["_id"]),
                "name": item["name"],
                "quantity": qty,
            }
        )
    return resolved, round(original_total, 2), fallback_image


def to_deal_response(doc: dict[str, Any]) -> DealResponse:
    orig = round(float(doc.get("original_price", 0.0)), 2)
    deal_p = round(float(doc.get("deal_price", 0.0)), 2)
    savings = round(max(0.0, orig - deal_p), 2)
    pct = round((savings / orig) * 100.0, 1) if orig > 0 else 0.0
    return DealResponse(
        id=str(doc["_id"]),
        title=doc["title"],
        description=doc.get("description") or "",
        image_url=doc.get("image_url"),
        items=[DealItemEntry(**e) for e in (doc.get("items") or [])],
        original_price=orig,
        deal_price=deal_p,
        savings_amount=savings,
        savings_percent=pct,
        is_active=bool(doc.get("is_active", True)),
        display_order=int(doc.get("display_order", 0)),
        created_at=doc["created_at"],
        updated_at=doc["updated_at"],
    )


def list_deals(*, active_only: bool = True, db: Database | None = None) -> list[DealResponse]:
    return [to_deal_response(d) for d in deal_repo.list_deals(active_only=active_only, db=db)]


def create_deal(
    payload: DealCreate,
    *,
    actor: dict[str, Any] | None = None,
    db: Database | None = None,
) -> DealResponse:
    resolved_items, orig_price, fallback_img = _resolve_deal_items(payload.items, db=db)
    img_url = payload.image_url.strip() if payload.image_url and payload.image_url.strip() else fallback_img
    doc = deal_repo.create_deal(
        {
            "title": payload.title,
            "description": payload.description,
            "image_url": img_url,
            "items": resolved_items,
            "original_price": orig_price,
            "deal_price": payload.deal_price,
            "is_active": payload.is_active,
            "display_order": payload.display_order,
        },
        db=db,
    )
    audit_service.log_event(
        module="deals",
        action="deal.created",
        summary=f"Created exclusive deal '{doc['title']}' at Rs. {float(doc['deal_price']):,.0f} (value Rs. {orig_price:,.0f})",
        actor=actor,
        entity_type="deal",
        entity_id=str(doc["_id"]),
        db=db,
    )
    return to_deal_response(doc)


def update_deal(
    deal_id: str,
    payload: DealUpdate,
    *,
    actor: dict[str, Any] | None = None,
    db: Database | None = None,
) -> DealResponse:
    raw = payload.model_dump(exclude_unset=True)
    updates: dict[str, Any] = {}
    if "title" in raw and raw["title"] is not None:
        updates["title"] = raw["title"].strip()
    if "description" in raw and raw["description"] is not None:
        updates["description"] = raw["description"].strip()
    if "image_url" in raw:
        val = raw["image_url"]
        updates["image_url"] = val.strip() if isinstance(val, str) and val.strip() else None
    if "deal_price" in raw and raw["deal_price"] is not None:
        updates["deal_price"] = round(float(raw["deal_price"]), 2)
    if "is_active" in raw and raw["is_active"] is not None:
        updates["is_active"] = bool(raw["is_active"])
    if "display_order" in raw and raw["display_order"] is not None:
        updates["display_order"] = int(raw["display_order"])
    if "items" in raw and payload.items is not None:
        resolved_items, orig_price, _ = _resolve_deal_items(payload.items, db=db)
        updates["items"] = resolved_items
        updates["original_price"] = orig_price
    updated = deal_repo.update_deal(deal_id, updates, db=db)
    audit_service.log_event(
        module="deals",
        action="deal.updated",
        summary=f"Updated exclusive deal '{updated['title']}'",
        actor=actor,
        entity_type="deal",
        entity_id=str(updated["_id"]),
        db=db,
    )
    return to_deal_response(updated)


def delete_deal(
    deal_id: str,
    *,
    actor: dict[str, Any] | None = None,
    db: Database | None = None,
) -> dict[str, str]:
    deleted = deal_repo.delete_deal(deal_id, db=db)
    audit_service.log_event(
        module="deals",
        action="deal.deleted",
        summary=f"Deleted exclusive deal '{deleted['title']}'",
        actor=actor,
        entity_type="deal",
        entity_id=str(deleted["_id"]),
        db=db,
    )
    return {"message": f"Deal '{deleted['title']}' deleted.", "id": str(deleted["_id"])}
