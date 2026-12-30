"""Health-check endpoint for verifying API and MongoDB connectivity."""

from datetime import datetime, timezone

from fastapi import APIRouter

from app.core.config import settings
from app.core.database import ping_mongo

router = APIRouter()


@router.get("/health")
def health_check() -> dict[str, object]:
    """Return service metadata and live MongoDB connectivity status."""
    db_connected = ping_mongo()
    return {
        "status": "ok",
        "service": settings.app_name,
        "version": settings.app_version,
        "environment": settings.environment,
        "database": "connected" if db_connected else "unreachable",
        "timestamp": datetime.now(timezone.utc).isoformat(),
    }
