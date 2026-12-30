"""Authentication REST routes: register, login, and get current user."""

from typing import Any

from fastapi import APIRouter, Depends, status
from pymongo.database import Database

from app.core.deps import get_current_user, get_db
from app.models.auth import ChangePasswordRequest, LoginRequest, RegisterRequest, TokenResponse
from app.models.user import UserResponse
from app.services import auth_service

router = APIRouter()


@router.post("/register", response_model=TokenResponse, status_code=status.HTTP_201_CREATED)
def register(payload: RegisterRequest, db: Database = Depends(get_db)) -> TokenResponse:
    """Register a new customer account and return an access token."""
    return auth_service.register_customer(payload, db=db)


@router.post("/login", response_model=TokenResponse, status_code=status.HTTP_200_OK)
def login(payload: LoginRequest, db: Database = Depends(get_db)) -> TokenResponse:
    """Authenticate an existing user and return a signed JWT access token."""
    return auth_service.login_user(payload, db=db)


@router.get("/me", response_model=UserResponse, status_code=status.HTTP_200_OK)
def get_me(current_user: dict[str, Any] = Depends(get_current_user)) -> UserResponse:
    """Return the profile of the currently authenticated user."""
    return auth_service.to_user_response(current_user)


@router.post("/change-password", status_code=status.HTTP_200_OK)
def change_password(
    payload: ChangePasswordRequest,
    current_user: dict[str, Any] = Depends(get_current_user),
    db: Database = Depends(get_db),
) -> dict[str, str]:
    """Update the authenticated user's password after verifying the current one."""
    return auth_service.change_password(payload, current_user=current_user, db=db)
