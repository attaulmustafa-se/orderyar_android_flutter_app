"""User profile and language preference REST routes."""

import secrets
from typing import Any

from fastapi import APIRouter, Depends, status
from pymongo.database import Database

from app.core.deps import get_current_user, get_db
from app.models.user import (
    LanguagePreferenceUpdate,
    ProfileUpdate,
    SavedAddress,
    SavedAddressCreate,
    UserResponse,
)
from app.repositories import user_repo
from app.services import auth_service
from app.utils.exceptions import NotFoundError

router = APIRouter()


@router.patch("/me", response_model=UserResponse, status_code=status.HTTP_200_OK)
def update_my_profile(
    payload: ProfileUpdate,
    current_user: dict[str, Any] = Depends(get_current_user),
    db: Database = Depends(get_db),
) -> UserResponse:
    """Allow the signed-in user to update their own name and phone number."""
    updated = user_repo.update_user_profile(
        str(current_user["_id"]),
        name=payload.name,
        phone=payload.phone,
        db=db,
    )
    if updated is None:
        raise NotFoundError("User not found.")
    return auth_service.to_user_response(updated)


@router.patch("/me/language", response_model=UserResponse, status_code=status.HTTP_200_OK)
def update_my_language(
    payload: LanguagePreferenceUpdate,
    current_user: dict[str, Any] = Depends(get_current_user),
    db: Database = Depends(get_db),
) -> UserResponse:
    """Persist the signed-in user's preferred language (`en`, `ur`, or `roman_ur`)."""
    updated = user_repo.update_user_language(
        str(current_user["_id"]),
        payload.preferred_language.value,
        db=db,
    )
    if updated is None:
        raise NotFoundError("User not found.")
    return auth_service.to_user_response(updated)


@router.get("/me/favorites", response_model=list[str])
def get_my_favorites(
    current_user: dict[str, Any] = Depends(get_current_user),
    db: Database = Depends(get_db),
) -> list[str]:
    doc = user_repo.get_user_by_id(str(current_user["_id"]), db=db) or {}
    return [str(x) for x in (doc.get("favorite_item_ids") or [])]


@router.post("/me/favorites/{menu_item_id}", response_model=list[str])
def add_my_favorite(
    menu_item_id: str,
    current_user: dict[str, Any] = Depends(get_current_user),
    db: Database = Depends(get_db),
) -> list[str]:
    return user_repo.add_favorite(str(current_user["_id"]), menu_item_id.strip(), db=db)


@router.delete("/me/favorites/{menu_item_id}", response_model=list[str])
def remove_my_favorite(
    menu_item_id: str,
    current_user: dict[str, Any] = Depends(get_current_user),
    db: Database = Depends(get_db),
) -> list[str]:
    return user_repo.remove_favorite(str(current_user["_id"]), menu_item_id.strip(), db=db)


@router.get("/me/addresses", response_model=list[SavedAddress])
def get_my_addresses(
    current_user: dict[str, Any] = Depends(get_current_user),
    db: Database = Depends(get_db),
) -> list[SavedAddress]:
    doc = user_repo.get_user_by_id(str(current_user["_id"]), db=db) or {}
    return [SavedAddress(**a) for a in (doc.get("saved_addresses") or [])]


@router.post("/me/addresses", response_model=list[SavedAddress], status_code=status.HTTP_201_CREATED)
def add_my_address(
    payload: SavedAddressCreate,
    current_user: dict[str, Any] = Depends(get_current_user),
    db: Database = Depends(get_db),
) -> list[SavedAddress]:
    addr = {
        "id": f"addr-{secrets.token_hex(4)}",
        "label": payload.label.strip(),
        "address_text": payload.address_text.strip(),
        "area_label": payload.area_label.strip() if payload.area_label else None,
        "lat": payload.lat,
        "lng": payload.lng,
        "is_default": payload.is_default,
    }
    rows = user_repo.add_saved_address(str(current_user["_id"]), addr, db=db)
    return [SavedAddress(**a) for a in rows]


@router.patch("/me/addresses/{address_id}/default", response_model=list[SavedAddress])
def set_default_address(
    address_id: str,
    current_user: dict[str, Any] = Depends(get_current_user),
    db: Database = Depends(get_db),
) -> list[SavedAddress]:
    rows = user_repo.set_default_saved_address(str(current_user["_id"]), address_id.strip(), db=db)
    return [SavedAddress(**a) for a in rows]


@router.delete("/me/addresses/{address_id}", response_model=list[SavedAddress])
def delete_my_address(
    address_id: str,
    current_user: dict[str, Any] = Depends(get_current_user),
    db: Database = Depends(get_db),
) -> list[SavedAddress]:
    rows = user_repo.delete_saved_address(str(current_user["_id"]), address_id.strip(), db=db)
    return [SavedAddress(**a) for a in rows]
