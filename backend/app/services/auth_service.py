"""Authentication business logic service."""

from typing import Any

from pymongo.database import Database

from app.core.security import (
    AuthenticationError,
    create_access_token,
    hash_password,
    verify_password,
)
from app.models.auth import ChangePasswordRequest, LoginRequest, RegisterRequest, TokenResponse
from app.models.user import UserResponse
from app.repositories import user_repo
from app.services import audit_service
from app.utils.constants import LanguageCode, UserRole


def to_user_response(doc: dict[str, Any]) -> UserResponse:
    """Convert a MongoDB user document into a public-safe UserResponse."""
    raw_lang = doc.get("preferred_language", LanguageCode.EN.value)
    try:
        lang = LanguageCode(raw_lang)
    except ValueError:
        lang = LanguageCode.EN
    return UserResponse(
        id=str(doc["_id"]),
        name=doc["name"],
        email=doc["email"],
        phone=doc.get("phone"),
        role=UserRole(doc["role"]),
        preferred_language=lang,
        is_active=bool(doc.get("is_active", True)),
        favorite_item_ids=[str(x) for x in (doc.get("favorite_item_ids") or [])],
        saved_addresses=list(doc.get("saved_addresses") or []),
        created_at=doc["created_at"],
        updated_at=doc["updated_at"],
    )


def register_customer(payload: RegisterRequest, db: Database | None = None) -> TokenResponse:
    """Register a new customer account (never allows self-assignment of admin role)."""
    password_hash = hash_password(payload.password)
    user_doc = user_repo.create_user(
        name=payload.name,
        email=payload.email,
        phone=payload.phone,
        password_hash=password_hash,
        role=UserRole.CUSTOMER,
        is_active=True,
        db=db,
    )
    token = create_access_token(subject=str(user_doc["_id"]), role=user_doc["role"])
    audit_service.log_event(
        module="auth",
        action="auth.registered",
        summary=f"New customer registered: {user_doc['name']} ({user_doc['email']})",
        actor=user_doc,
        entity_type="user",
        entity_id=str(user_doc["_id"]),
        db=db,
    )
    return TokenResponse(access_token=token, user=to_user_response(user_doc))


def login_user(payload: LoginRequest, db: Database | None = None) -> TokenResponse:
    """Authenticate a user by email/password and issue a signed JWT."""
    user_doc = user_repo.get_user_by_email(payload.email, db=db)
    if user_doc is None or not verify_password(payload.password, user_doc["password_hash"]):
        raise AuthenticationError("Invalid email or password.")
    if not user_doc.get("is_active", False):
        raise AuthenticationError("User account is inactive.")

    token = create_access_token(subject=str(user_doc["_id"]), role=user_doc["role"])
    if user_doc.get("role") == UserRole.ADMIN.value:
        audit_service.log_event(
            module="auth",
            action="auth.admin_login",
            summary=f"Admin signed in: {user_doc['email']}",
            actor=user_doc,
            entity_type="user",
            entity_id=str(user_doc["_id"]),
            db=db,
        )
    return TokenResponse(access_token=token, user=to_user_response(user_doc))


def change_password(
    payload: ChangePasswordRequest,
    current_user: dict[str, Any],
    db: Database | None = None,
) -> dict[str, str]:
    """Verify the current password before replacing it with a new bcrypt hash."""
    if not verify_password(payload.current_password, current_user["password_hash"]):
        raise AuthenticationError("Current password is incorrect.")
    if payload.new_password == payload.current_password:
        from app.utils.exceptions import ValidationError

        raise ValidationError("New password must be different from your current password.")

    new_hash = hash_password(payload.new_password)
    user_repo.update_password_hash(str(current_user["_id"]), new_hash, db=db)
    audit_service.log_event(
        module="auth",
        action="auth.password_changed",
        summary=f"Password updated for {current_user['email']}",
        actor=current_user,
        entity_type="user",
        entity_id=str(current_user["_id"]),
        db=db,
    )
    return {"message": "Password updated successfully."}
