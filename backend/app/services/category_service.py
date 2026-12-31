"""Category business logic service."""

from typing import Any

from pymongo.database import Database

from app.models.category import CategoryCreate, CategoryResponse, CategoryUpdate
from app.repositories import category_repo


def to_category_response(doc: dict[str, Any]) -> CategoryResponse:
    return CategoryResponse(
        id=str(doc["_id"]),
        name=doc["name"],
        slug=doc["slug"],
        description=doc.get("description"),
        image_url=doc.get("image_url"),
        display_order=int(doc.get("display_order", 0)),
        is_active=bool(doc.get("is_active", True)),
        created_at=doc["created_at"],
        updated_at=doc["updated_at"],
    )


def get_all_categories(active_only: bool = True, db: Database | None = None) -> list[CategoryResponse]:
    docs = category_repo.list_categories(active_only=active_only, db=db)
    return [to_category_response(doc) for doc in docs]


def create_category(payload: CategoryCreate, db: Database | None = None) -> CategoryResponse:
    doc = category_repo.create_category(
        name=payload.name,
        description=payload.description,
        image_url=payload.image_url,
        display_order=payload.display_order,
        is_active=payload.is_active,
        db=db,
    )
    return to_category_response(doc)


def update_category(
    category_id: str,
    payload: CategoryUpdate,
    db: Database | None = None,
) -> CategoryResponse:
    updates = payload.model_dump(exclude_none=True)
    if not updates:
        existing = category_repo.get_category_by_id(category_id, db=db)
        if existing is None:
            from app.utils.exceptions import NotFoundError

            raise NotFoundError(f"Category '{category_id}' not found.")
        return to_category_response(existing)
    doc = category_repo.update_category(category_id, updates, db=db)
    return to_category_response(doc)


def delete_category(category_id: str, db: Database | None = None) -> dict[str, str]:
    deleted = category_repo.delete_category(category_id, db=db)
    return {"message": f"Category '{deleted['name']}' deleted.", "id": str(deleted["_id"])}
