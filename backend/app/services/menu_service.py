"""Menu management business logic service (shared by REST and AI agent tools)."""

from typing import Any

from pymongo.database import Database

from app.models.menu import (
    AddonGroup,
    AvailabilityToggleRequest,
    MenuItemCreate,
    MenuItemResponse,
    MenuItemUpdate,
)
from app.repositories import category_repo, inventory_repo, menu_repo
from app.services import audit_service
from app.utils.exceptions import NotFoundError


def to_menu_item_response(doc: dict[str, Any]) -> MenuItemResponse:
    """Serialize a MongoDB menu item document into a MenuItemResponse."""
    return MenuItemResponse(
        id=str(doc["_id"]),
        name=doc["name"],
        slug=doc["slug"],
        description=doc["description"],
        category_id=str(doc["category_id"]),
        category_name=doc.get("category_name"),
        price=float(doc["price"]),
        currency=doc.get("currency", "PKR"),
        is_available=bool(doc.get("is_available", False)),
        image_url=doc["image_url"],
        image_id=str(doc["image_id"]) if doc.get("image_id") else None,
        ar_enabled=bool(doc.get("ar_enabled", False)),
        model_3d_url=doc.get("model_3d_url"),
        model_3d_id=str(doc["model_3d_id"]) if doc.get("model_3d_id") else None,
        has_spice_level=bool(doc.get("has_spice_level", False)),
        addon_groups=[AddonGroup(**g) for g in (doc.get("addon_groups") or [])],
        tags=list(doc.get("tags", [])),
        prep_time_minutes=int(doc.get("prep_time_minutes", 15)),
        stock_quantity=doc.get("stock_quantity"),
        low_stock_threshold=doc.get("low_stock_threshold"),
        created_at=doc["created_at"],
        updated_at=doc["updated_at"],
    )


def list_menu_items(
    *,
    category_id: str | None = None,
    search: str | None = None,
    available_only: bool = False,
    max_price: float | None = None,
    db: Database | None = None,
) -> list[MenuItemResponse]:
    docs = menu_repo.get_menu_with_inventory(
        category_id=category_id,
        search=search,
        available_only=available_only,
        max_price=max_price,
        db=db,
    )
    return [to_menu_item_response(doc) for doc in docs]


def get_menu_item(item_id: str, db: Database | None = None) -> MenuItemResponse:
    doc = menu_repo.get_menu_item_with_inventory_by_id(item_id, db=db)
    if doc is None:
        raise NotFoundError(f"Menu item '{item_id}' not found.")
    return to_menu_item_response(doc)


def create_menu_item(
    payload: MenuItemCreate,
    db: Database | None = None,
    actor: dict[str, Any] | None = None,
) -> MenuItemResponse:
    category = category_repo.get_category_by_id(payload.category_id, db=db)
    if category is None:
        raise NotFoundError(f"Category '{payload.category_id}' not found.")

    menu_doc = menu_repo.create_menu_item(
        name=payload.name,
        description=payload.description,
        category_id=payload.category_id,
        price=payload.price,
        currency=payload.currency,
        is_available=payload.is_available,
        image_url=payload.image_url,
        image_id=payload.image_id,
        ar_enabled=payload.ar_enabled,
        model_3d_url=payload.model_3d_url,
        model_3d_id=payload.model_3d_id,
        has_spice_level=payload.has_spice_level,
        addon_groups=[g.model_dump() for g in payload.addon_groups],
        tags=payload.tags,
        prep_time_minutes=payload.prep_time_minutes,
        db=db,
    )
    inventory_repo.create_inventory_record(
        menu_item_id=menu_doc["_id"],
        stock_quantity=payload.initial_stock,
        low_stock_threshold=payload.low_stock_threshold,
        unit=payload.unit,
        db=db,
    )
    enriched = menu_repo.get_menu_item_with_inventory_by_id(menu_doc["_id"], db=db)
    assert enriched is not None
    audit_service.log_event(
        module="menu",
        action="menu.created",
        summary=f"Added menu item '{enriched['name']}' at Rs. {float(enriched['price']):,.0f}",
        actor=actor,
        entity_type="menu_item",
        entity_id=str(enriched["_id"]),
        details={"price": float(enriched["price"]), "category": enriched.get("category_name")},
        db=db,
    )
    return to_menu_item_response(enriched)


def update_menu_item(
    item_id: str,
    payload: MenuItemUpdate,
    db: Database | None = None,
    actor: dict[str, Any] | None = None,
) -> MenuItemResponse:
    existing = menu_repo.get_menu_item_by_id(item_id, db=db)
    if existing is None:
        raise NotFoundError(f"Menu item '{item_id}' not found.")

    updates = payload.model_dump(exclude_none=True)
    if "category_id" in updates:
        category = category_repo.get_category_by_id(updates["category_id"], db=db)
        if category is None:
            raise NotFoundError(f"Category '{updates['category_id']}' not found.")
    if updates:
        menu_repo.update_menu_item(item_id, updates, db=db)

    enriched = menu_repo.get_menu_item_with_inventory_by_id(item_id, db=db)
    assert enriched is not None
    changes: list[str] = []
    if "price" in updates and float(updates["price"]) != float(existing.get("price", 0)):
        changes.append(f"price Rs. {float(existing['price']):,.0f} -> Rs. {float(updates['price']):,.0f}")
    if "model_3d_url" in updates and updates["model_3d_url"] != existing.get("model_3d_url"):
        changes.append("3D/AR model updated" if updates["model_3d_url"] else "3D/AR model removed")
    if "name" in updates and updates["name"] != existing.get("name"):
        changes.append(f"renamed to '{updates['name']}'")
    detail_note = f" ({', '.join(changes)})" if changes else ""
    audit_service.log_event(
        module="menu",
        action="menu.updated",
        summary=f"Updated menu item '{enriched['name']}'{detail_note}",
        actor=actor,
        entity_type="menu_item",
        entity_id=str(enriched["_id"]),
        details={"changed_fields": sorted(updates.keys())},
        db=db,
    )
    return to_menu_item_response(enriched)


def toggle_menu_availability(
    item_id: str,
    payload: AvailabilityToggleRequest | None = None,
    db: Database | None = None,
    actor: dict[str, Any] | None = None,
) -> MenuItemResponse:
    existing = menu_repo.get_menu_item_by_id(item_id, db=db)
    if existing is None:
        raise NotFoundError(f"Menu item '{item_id}' not found.")

    if payload is not None and payload.is_available is not None:
        new_status = payload.is_available
    else:
        new_status = not bool(existing.get("is_available", False))

    menu_repo.update_menu_item(item_id, {"is_available": new_status}, db=db)
    enriched = menu_repo.get_menu_item_with_inventory_by_id(item_id, db=db)
    assert enriched is not None
    state_label = "available" if new_status else "unavailable"
    audit_service.log_event(
        module="menu",
        action="menu.availability_changed",
        summary=f"Marked '{enriched['name']}' as {state_label}",
        actor=actor,
        entity_type="menu_item",
        entity_id=str(enriched["_id"]),
        details={"is_available": new_status},
        db=db,
    )
    return to_menu_item_response(enriched)


def delete_menu_item(
    item_id: str,
    db: Database | None = None,
    actor: dict[str, Any] | None = None,
) -> dict[str, str]:
    deleted = menu_repo.delete_menu_item(item_id, db=db)
    inventory_repo.delete_inventory_by_menu_item(deleted["_id"], db=db)
    audit_service.log_event(
        module="menu",
        action="menu.deleted",
        summary=f"Deleted menu item '{deleted['name']}'",
        actor=actor,
        entity_type="menu_item",
        entity_id=str(deleted["_id"]),
        db=db,
    )
    return {"message": f"Menu item '{deleted['name']}' deleted.", "id": str(deleted["_id"])}
