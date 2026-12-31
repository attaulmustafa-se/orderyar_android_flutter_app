"""Application configuration loaded from environment variables."""

from functools import lru_cache
from typing import List

from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    """Typed application settings backed by `.env`."""

    model_config = SettingsConfigDict(
        env_file=".env",
        env_file_encoding="utf-8",
        case_sensitive=False,
        extra="ignore",
    )

    # Application
    app_name: str = "Orderyar API"
    app_version: str = "0.1.0"
    environment: str = "development"
    debug: bool = True
    api_v1_prefix: str = "/api/v1"

    # Server
    host: str = "0.0.0.0"
    port: int = 8000

    # CORS (comma-separated string parsed via property)
    cors_origins: str = "http://localhost:5173,http://127.0.0.1:5173"

    # MongoDB
    mongo_uri: str = "mongodb://localhost:27017"
    mongo_db_name: str = "orderyar_db"

    # JWT
    jwt_secret_key: str = "dev-only-insecure-secret-key-change-in-env-32bytes"
    jwt_algorithm: str = "HS256"
    jwt_expire_minutes: int = 10080  # 7 days for smooth mobile session persistence

    # Google Gemini API
    gemini_api_key: str = ""
    gemini_model: str = "gemini-3.5-flash-lite"

    # Restaurant defaults
    default_currency: str = "PKR"
    default_tax_rate: float = 0.0
    default_delivery_fee: float = 150.0

    # Uploads (Local disk by default; auto-switches to Cloudinary when credentials are set)
    upload_dir: str = "uploads"
    max_upload_size_bytes: int = 5 * 1024 * 1024  # 5 MB
    public_base_url: str = ""  # Optional override (e.g. https://api.example.com)
    cloudinary_cloud_name: str = ""
    cloudinary_api_key: str = ""
    cloudinary_api_secret: str = ""
    cloudinary_folder: str = "orderyar"

    # Optional Safepay online payment gateway (auto-uses sandbox/demo checkout when unset)
    safepay_api_key: str = ""
    safepay_secret_key: str = ""
    safepay_env: str = "sandbox"

    @property
    def safepay_enabled(self) -> bool:
        return bool(self.safepay_api_key.strip() and self.safepay_secret_key.strip())

    @property
    def cloudinary_enabled(self) -> bool:
        """Return True when all three Cloudinary credentials are configured."""
        return bool(
            self.cloudinary_cloud_name.strip()
            and self.cloudinary_api_key.strip()
            and self.cloudinary_api_secret.strip()
        )

    # Optional seed script values (loaded from .env, never hardcoded secrets)
    seed_admin_name: str = "Restaurant Admin"
    seed_admin_email: str = ""
    seed_admin_password: str = ""
    seed_customer_name: str = "Sample Customer"
    seed_customer_email: str = ""
    seed_customer_password: str = ""

    @property
    def cors_origins_list(self) -> List[str]:
        """Return parsed list of allowed CORS origins (reject wildcard in production)."""
        origins = [
            origin.strip()
            for origin in self.cors_origins.split(",")
            if origin.strip()
        ]
        if self.environment.lower() == "production":
            return [o for o in origins if o != "*"]
        return origins

    def validate_runtime_security(self) -> None:
        """Fail fast if insecure default secrets are used in production mode."""
        if self.environment.lower() == "production":
            if (
                not self.jwt_secret_key
                or "dev-only" in self.jwt_secret_key
                or len(self.jwt_secret_key) < 32
            ):
                raise RuntimeError(
                    "Production requires JWT_SECRET_KEY set to a random secret of at least 32 characters."
                )


@lru_cache
def get_settings() -> Settings:
    """Return a cached Settings singleton."""
    return Settings()


settings = get_settings()
