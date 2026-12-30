"""Shared pytest fixtures using an isolated temporary MongoDB database."""

import pytest
from fastapi.testclient import TestClient
from pymongo import MongoClient

from app.core.config import settings
from app.core.database import init_database
from app.core.deps import get_db
from app.core.security import create_access_token, hash_password
from app.main import app
from app.repositories import user_repo
from app.utils.constants import UserRole
from seed import seed_all


@pytest.fixture(scope="module")
def api_db():
    client = MongoClient(settings.mongo_uri, serverSelectionTimeoutMS=3000, tz_aware=True)
    db_name = f"{settings.mongo_db_name}_api_tests"
    client.drop_database(db_name)
    db = client[db_name]
    init_database(db)
    seed_all(db)
    yield db
    client.drop_database(db_name)
    client.close()


@pytest.fixture(scope="module")
def client(api_db):
    def _override_get_db():
        return api_db

    app.dependency_overrides[get_db] = _override_get_db
    with TestClient(app) as test_client:
        yield test_client
    app.dependency_overrides.clear()


@pytest.fixture(scope="module")
def admin_headers(api_db) -> dict[str, str]:
    admin = user_repo.get_user_by_email("admin@orderyar.local", db=api_db)
    assert admin is not None
    token = create_access_token(subject=str(admin["_id"]), role=UserRole.ADMIN.value)
    return {"Authorization": f"Bearer {token}"}


@pytest.fixture(scope="module")
def customer_headers(api_db) -> dict[str, str]:
    customer = user_repo.get_user_by_email("customer@orderyar.local", db=api_db)
    assert customer is not None
    token = create_access_token(subject=str(customer["_id"]), role=UserRole.CUSTOMER.value)
    return {"Authorization": f"Bearer {token}"}


@pytest.fixture(scope="module")
def second_customer_headers(api_db) -> dict[str, str]:
    user = user_repo.get_user_by_email("second@orderyar.local", db=api_db)
    if user is None:
        user = user_repo.create_user(
            name="Bilal Ahmed",
            email="second@orderyar.local",
            password_hash=hash_password("TestPass123!"),
            role=UserRole.CUSTOMER,
            db=api_db,
        )
    token = create_access_token(subject=str(user["_id"]), role=UserRole.CUSTOMER.value)
    return {"Authorization": f"Bearer {token}"}
