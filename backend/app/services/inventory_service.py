"""Inventory and live stock verification service (shared by REST and AI agent tools)."""

from typing import Any

from pymongo.database import Database

from app.models.inventory import (
    InventoryAdjust,
    InventoryResponse,
    StockCheckItem,
    StockCheckResult,
)
from app.repositories import inventory_repo, menu_repo
from app.services import audit_service
from app.utils.exceptions import NotFoundError


def _to_inventory_response(doc: dict[str, Any]) -> InventoryResponse:
    qty = int(doc["stock_quantity"])
    threshold = int(doc.get("low_stock_threshold", 0))
    return InventoryResponse(
        id=str(doc["_id"]),
        menu_item_id=str(doc["menu_item_id"]),
        stock_quantity=qty,
        low_stock_threshold=threshold,
        unit=doc.get("unit", "serving"),
        menu_item_name=doc.get("menu_item_name"),
        menu_item_price=float(doc["menu_item_price"]) if doc.get("menu_item_price") is not None else None,
        menu_item_is_available=doc.get("menu_item_is_available"),
        is_low_stock=qty <= threshold,
        is_out_of_stock=qty == 0,
        last_restocked_at=doc.get("last_restocked_at"),
        created_at=doc["created_at"],
        updated_at=doc["updated_at"],
    )


def get_inventory_list(
    low_stock_only: bool = False,
    db: Database | None = None,
) -> list[InventoryResponse]:
    docs = inventory_repo.list_all_inventory_with_menu(low_stock_only=low_stock_only, db=db)
    return [_to_inventory_response(doc) for doc in docs]


def update_stock(
    menu_item_id: str,
    payload: InventoryAdjust,
    db: Database | None = None,
    actor: dict[str, Any] | None = None,
) -> InventoryResponse:
    previous = inventory_repo.get_inventory_by_menu_item(menu_item_id, db=db)
    old_qty = int(previous["stock_quantity"]) if previous else None
    updated = inventory_repo.update_inventory_record(
        menu_item_id,
        stock_quantity=payload.stock_quantity,
        low_stock_threshold=payload.low_stock_threshold,
        unit=payload.unit,
        db=db,
    )
    menu_doc = menu_repo.get_menu_item_by_id(menu_item_id, db=db)
    item_name = menu_doc.get("name") if menu_doc is not None else menu_item_id
    if menu_doc is not None:
        updated["menu_item_name"] = menu_doc.get("name")
        updated["menu_item_price"] = menu_doc.get("price")
        updated["menu_item_is_available"] = menu_doc.get("is_available")
    new_qty = int(updated["stock_quantity"])
    qty_text = f"{old_qty} -> {new_qty}" if old_qty is not None else str(new_qty)
    audit_service.log_event(
        module="inventory",
        action="inventory.updated",
        summary=f"Adjusted stock for '{item_name}': {qty_text} {updated.get('unit', 'serving')}",
        actor=actor,
        entity_type="inventory",
        entity_id=str(menu_item_id),
        details={"old_stock": old_qty, "new_stock": new_qty},
        db=db,
    )
    return _to_inventory_response(updated)


def check_item_stock(
    menu_item_id: str,
    quantity: int = 1,
    db: Database | None = None,
) -> StockCheckResult:
    live = menu_repo.get_live_price_and_stock(menu_item_id, db=db)
    if live is None:
        raise NotFoundError(f"Menu item '{menu_item_id}' not found.")

    available_stock = int(live.get("stock_quantity", 0))
    is_menu_available = bool(live.get("is_available", False))
    return StockCheckResult(
        menu_item_id=str(live["_id"]),
        name=live["name"],
        requested_quantity=quantity,
        available_stock=available_stock,
        is_menu_available=is_menu_available,
        in_stock=is_menu_available and available_stock >= quantity,
        unit_price=float(live["price"]),
    )


def check_batch_stock(
    items: list[StockCheckItem],
    db: Database | None = None,
) -> list[StockCheckResult]:
    return [check_item_stock(entry.menu_item_id, entry.quantity, db=db) for entry in items]
