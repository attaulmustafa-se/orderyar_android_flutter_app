"""User profile and language preference REST routes."""

from typing import Any

from fastapi import APIRouter, Depends, status
from pymongo.database import Database

from app.core.deps import get_current_user, get_db
from app.models.user import LanguagePreferenceUpdate, ProfileUpdate, UserResponse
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
