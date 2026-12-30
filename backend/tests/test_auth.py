"""Tests for Authentication REST API (/api/v1/auth)."""


def test_register_forces_customer_role_and_returns_token(client) -> None:
    response = client.post(
        "/api/v1/auth/register",
        json={
            "name": "Usman Tariq",
            "email": "usman@example.com",
            "password": "StrongPassword123",
            "phone": "+92-300-5551234",
            "role": "admin",  # Attempted privilege escalation must be ignored
        },
    )
    assert response.status_code == 201
    data = response.json()
    assert data["token_type"] == "bearer"
    assert data["access_token"]
    assert data["user"]["role"] == "customer"
    assert data["user"]["email"] == "usman@example.com"
    assert "password_hash" not in data["user"]


def test_register_duplicate_email_returns_409(client) -> None:
    response = client.post(
        "/api/v1/auth/register",
        json={
            "name": "Duplicate User",
            "email": "usman@example.com",
            "password": "AnotherPassword123",
        },
    )
    assert response.status_code == 409


def test_login_success_and_invalid_password(client) -> None:
    bad = client.post(
        "/api/v1/auth/login",
        json={"email": "usman@example.com", "password": "WrongPassword"},
    )
    assert bad.status_code == 401

    ok = client.post(
        "/api/v1/auth/login",
        json={"email": "usman@example.com", "password": "StrongPassword123"},
    )
    assert ok.status_code == 200
    token = ok.json()["access_token"]

    me = client.get("/api/v1/auth/me", headers={"Authorization": f"Bearer {token}"})
    assert me.status_code == 200
    assert me.json()["email"] == "usman@example.com"


def test_me_requires_valid_token(client) -> None:
    assert client.get("/api/v1/auth/me").status_code == 401
    assert (
        client.get("/api/v1/auth/me", headers={"Authorization": "Bearer not-a-real-token"}).status_code
        == 401
    )


def test_change_password_verifies_current_and_updates(client) -> None:
    reg = client.post(
        "/api/v1/auth/register",
        json={
            "name": "Pwd Test User",
            "email": "pwdtest@orderyar.local",
            "password": "OldPassword123!",
        },
    )
    assert reg.status_code == 201
    headers = {"Authorization": f"Bearer {reg.json()['access_token']}"}

    bad = client.post(
        "/api/v1/auth/change-password",
        json={"current_password": "WrongPassword!", "new_password": "NewPassword456!"},
        headers=headers,
    )
    assert bad.status_code == 401

    same = client.post(
        "/api/v1/auth/change-password",
        json={"current_password": "OldPassword123!", "new_password": "OldPassword123!"},
        headers=headers,
    )
    assert same.status_code == 400

    ok = client.post(
        "/api/v1/auth/change-password",
        json={"current_password": "OldPassword123!", "new_password": "NewPassword456!"},
        headers=headers,
    )
    assert ok.status_code == 200

    assert (
        client.post(
            "/api/v1/auth/login",
            json={"email": "pwdtest@orderyar.local", "password": "OldPassword123!"},
        ).status_code
        == 401
    )
    assert (
        client.post(
            "/api/v1/auth/login",
            json={"email": "pwdtest@orderyar.local", "password": "NewPassword456!"},
        ).status_code
        == 200
    )
