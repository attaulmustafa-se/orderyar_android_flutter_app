"""Sales reports and analytics REST routes (admin only)."""

from typing import Any, Literal

from fastapi import APIRouter, Depends, Query, Response, status
from pydantic import BaseModel, Field
from pymongo.database import Database

from app.core.deps import get_db, require_admin
from app.models.report import BestSellingItem, SalesSeriesReport, TotalOrdersReport
from app.services import pdf_report_service, report_analyst_service, report_service

router = APIRouter()


@router.get("/daily-sales", response_model=SalesSeriesReport, status_code=status.HTTP_200_OK)
def daily_sales(
    days: int = Query(default=7, ge=1, le=90),
    _admin: dict[str, Any] = Depends(require_admin),
    db: Database = Depends(get_db),
) -> SalesSeriesReport:
    """Aggregate daily sales revenue and order counts (admin only)."""
    return report_service.get_daily_sales(days=days, db=db)


@router.get("/monthly-sales", response_model=SalesSeriesReport, status_code=status.HTTP_200_OK)
def monthly_sales(
    months: int = Query(default=6, ge=1, le=24),
    _admin: dict[str, Any] = Depends(require_admin),
    db: Database = Depends(get_db),
) -> SalesSeriesReport:
    """Aggregate monthly sales revenue and order counts (admin only)."""
    return report_service.get_monthly_sales(months=months, db=db)


@router.get("/total-orders", response_model=TotalOrdersReport, status_code=status.HTTP_200_OK)
def total_orders(
    _admin: dict[str, Any] = Depends(require_admin),
    db: Database = Depends(get_db),
) -> TotalOrdersReport:
    """Return total orders, revenue, average order value, and status breakdown (admin only)."""
    return report_service.get_total_orders_report(db=db)


@router.get(
    "/best-selling-items",
    response_model=list[BestSellingItem],
    status_code=status.HTTP_200_OK,
)
def best_selling_items(
    limit: int = Query(default=5, ge=1, le=50),
    _admin: dict[str, Any] = Depends(require_admin),
    db: Database = Depends(get_db),
) -> list[BestSellingItem]:
    """Return top-selling menu items by quantity sold (admin only)."""
    return report_service.get_best_selling_items(limit=limit, db=db)


@router.get("/export/pdf", status_code=status.HTTP_200_OK)
def export_sales_report_pdf(
    period: Literal["weekly", "monthly", "bimonthly", "yearly"] = Query(
        default="monthly",
        description="Report window: weekly (7d), monthly (30d), bimonthly (60d), or yearly (12m).",
    ),
    include_ai: bool = Query(
        default=True,
        description="Include Gemini AI executive summary and recommendations grounded on verified DB metrics.",
    ),
    admin_user: dict[str, Any] = Depends(require_admin),
    db: Database = Depends(get_db),
) -> Response:
    """Generate and download an official branded PDF sales report with vector charts (admin only)."""
    pdf_bytes, filename = pdf_report_service.generate_sales_report_pdf(
        period=period,
        include_ai=include_ai,
        admin_user=admin_user,
        db=db,
    )
    return Response(
        content=pdf_bytes,
        media_type="application/pdf",
        headers={"Content-Disposition": f'attachment; filename="{filename}"'},
    )


class AnalystChatRequest(BaseModel):
    question: str = Field(..., min_length=2, max_length=600)
    period: Literal["weekly", "monthly", "bimonthly", "yearly"] = "monthly"
    session_id: str = Field(default="default-admin-analyst", min_length=3, max_length=80)


@router.get("/history", status_code=status.HTTP_200_OK)
def get_report_history(
    limit: int = Query(default=20, ge=1, le=100),
    _admin: dict[str, Any] = Depends(require_admin),
    db: Database = Depends(get_db),
) -> list[dict[str, Any]]:
    """Return past generated PDF report snapshots for comparison & history."""
    return pdf_report_service.list_report_history(limit=limit, db=db)


@router.get("/analyst-chat", status_code=status.HTTP_200_OK)
def get_analyst_chat_history(
    session_id: str = Query(default="default-admin-analyst"),
    _admin: dict[str, Any] = Depends(require_admin),
    db: Database = Depends(get_db),
) -> dict[str, Any]:
    """Return saved Admin Report AI Analyst conversation messages."""
    return {
        "session_id": session_id,
        "messages": report_analyst_service.get_chat_messages(session_id, db=db),
    }


@router.post("/analyst-chat", status_code=status.HTTP_200_OK)
def post_analyst_chat(
    payload: AnalystChatRequest,
    admin_user: dict[str, Any] = Depends(require_admin),
    db: Database = Depends(get_db),
) -> dict[str, Any]:
    """Discuss live period analytics and earlier report history with the AI Analyst."""
    return report_analyst_service.ask_report_analyst(
        question=payload.question,
        period=payload.period,
        session_id=payload.session_id,
        admin_user=admin_user,
        db=db,
    )


@router.get("/delivery-heatmap", status_code=status.HTTP_200_OK)
def get_delivery_heatmap(
    days: int = Query(default=30, ge=1, le=365),
    _admin: dict[str, Any] = Depends(require_admin),
    db: Database = Depends(get_db),
) -> dict[str, Any]:
    """Aggregate real customer delivery zones and GPS points for the Admin heatmap."""
    from datetime import datetime, timedelta, timezone
    from collections import Counter
    from app.utils.constants import CollectionName

    since = datetime.now(timezone.utc) - timedelta(days=days)
    orders = list(
        db[CollectionName.ORDERS.value].find(
            {"created_at": {"$gte": since}},
            {"order_type": 1, "total": 1, "delivery_location": 1, "notes": 1, "created_at": 1},
        )
    )
    zone_counts: Counter[str] = Counter()
    zone_revenue: dict[str, float] = {}
    points: list[dict[str, Any]] = []
    for o in orders:
        loc = o.get("delivery_location") or {}
        area = (loc.get("area_label") or "").strip()
        if not area and loc.get("address_text"):
            parts = [p.strip() for p in str(loc["address_text"]).split(",") if p.strip()]
            area = parts[-1][:40] if parts else ""
        if not area:
            if o.get("order_type") == "dine_in":
                area = "Dine-In (In-Store)"
            elif o.get("order_type") == "takeaway":
                area = "Takeaway Counter"
            else:
                area = "Unspecified Area"
        zone_counts[area] += 1
        zone_revenue[area] = round(zone_revenue.get(area, 0.0) + float(o.get("total", 0.0)), 2)
        if loc.get("lat") is not None and loc.get("lng") is not None:
            points.append({
                "area": area,
                "lat": float(loc["lat"]),
                "lng": float(loc["lng"]),
                "total": float(o.get("total", 0.0)),
            })
    zones = [
        {"zone": z, "orders": cnt, "revenue": zone_revenue.get(z, 0.0)}
        for z, cnt in zone_counts.most_common(12)
    ]
    return {
        "days": days,
        "total_orders": len(orders),
        "gps_points_count": len(points),
        "zones": zones,
        "points": points[:300],
    }
