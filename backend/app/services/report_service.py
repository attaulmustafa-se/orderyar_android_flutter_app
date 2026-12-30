"""Sales reporting service backed by live MongoDB aggregation pipelines."""

from datetime import datetime, timedelta, timezone
from typing import Any

from pymongo.database import Database

from app.core.config import settings
from app.core.database import get_database
from app.models.report import (
    BestSellingItem,
    SalesPeriodEntry,
    SalesSeriesReport,
    TotalOrdersReport,
)
from app.utils.constants import CollectionName, OrderStatus


def _orders_col(db: Database | None = None):
    return (db if db is not None else get_database())[CollectionName.ORDERS.value]


def get_daily_sales(days: int = 7, db: Database | None = None) -> SalesSeriesReport:
    """Aggregate daily order count and revenue over the last `days` UTC days."""
    since = (datetime.now(timezone.utc) - timedelta(days=days - 1)).replace(
        hour=0, minute=0, second=0, microsecond=0
    )
    pipeline: list[dict[str, Any]] = [
        {"$match": {"created_at": {"$gte": since}, "status": {"$ne": OrderStatus.CANCELLED.value}}},
        {
            "$group": {
                "_id": {"$dateToString": {"format": "%Y-%m-%d", "date": "$created_at"}},
                "order_count": {"$sum": 1},
                "revenue": {"$sum": "$total"},
            }
        },
        {"$sort": {"_id": 1}},
    ]
    rows = list(_orders_col(db).aggregate(pipeline))
    entries = [
        SalesPeriodEntry(
            period=row["_id"],
            order_count=int(row["order_count"]),
            revenue=round(float(row["revenue"]), 2),
        )
        for row in rows
    ]
    return SalesSeriesReport(
        granularity="daily",
        currency=settings.default_currency,
        total_orders=sum(e.order_count for e in entries),
        total_revenue=round(sum(e.revenue for e in entries), 2),
        entries=entries,
    )


def get_monthly_sales(months: int = 6, db: Database | None = None) -> SalesSeriesReport:
    """Aggregate monthly order count and revenue over the last `months`."""
    now = datetime.now(timezone.utc)
    # Approximate start of the earliest month in the window
    total_months = (now.year * 12 + (now.month - 1)) - (months - 1)
    start_year, start_month = divmod(total_months, 12)
    since = datetime(start_year, start_month + 1, 1, tzinfo=timezone.utc)

    pipeline: list[dict[str, Any]] = [
        {"$match": {"created_at": {"$gte": since}, "status": {"$ne": OrderStatus.CANCELLED.value}}},
        {
            "$group": {
                "_id": {"$dateToString": {"format": "%Y-%m", "date": "$created_at"}},
                "order_count": {"$sum": 1},
                "revenue": {"$sum": "$total"},
            }
        },
        {"$sort": {"_id": 1}},
    ]
    rows = list(_orders_col(db).aggregate(pipeline))
    entries = [
        SalesPeriodEntry(
            period=row["_id"],
            order_count=int(row["order_count"]),
            revenue=round(float(row["revenue"]), 2),
        )
        for row in rows
    ]
    return SalesSeriesReport(
        granularity="monthly",
        currency=settings.default_currency,
        total_orders=sum(e.order_count for e in entries),
        total_revenue=round(sum(e.revenue for e in entries), 2),
        entries=entries,
    )


def get_total_orders_report(db: Database | None = None) -> TotalOrdersReport:
    """Return total orders, total revenue, average order value, and status breakdown."""
    pipeline: list[dict[str, Any]] = [
        {
            "$group": {
                "_id": "$status",
                "count": {"$sum": 1},
                "revenue": {"$sum": "$total"},
            }
        }
    ]
    rows = list(_orders_col(db).aggregate(pipeline))
    breakdown = {status.value: 0 for status in OrderStatus}
    total_orders = 0
    total_revenue = 0.0
    for row in rows:
        status_label = str(row["_id"])
        count = int(row["count"])
        revenue = float(row["revenue"])
        breakdown[status_label] = count
        if status_label != OrderStatus.CANCELLED.value:
            total_orders += count
            total_revenue += revenue

    total_revenue = round(total_revenue, 2)
    avg_value = round(total_revenue / total_orders, 2) if total_orders > 0 else 0.0
    return TotalOrdersReport(
        currency=settings.default_currency,
        total_orders=total_orders,
        total_revenue=total_revenue,
        average_order_value=avg_value,
        status_breakdown=breakdown,
    )


def get_best_selling_items(limit: int = 5, db: Database | None = None) -> list[BestSellingItem]:
    """Return top-selling menu items ordered by total quantity sold."""
    pipeline: list[dict[str, Any]] = [
        {"$match": {"status": {"$ne": OrderStatus.CANCELLED.value}}},
        {"$unwind": "$items"},
        {
            "$group": {
                "_id": "$items.menu_item_id",
                "name": {"$first": "$items.name"},
                "quantity_sold": {"$sum": "$items.quantity"},
                "total_revenue": {"$sum": "$items.line_total"},
            }
        },
        {"$sort": {"quantity_sold": -1, "total_revenue": -1}},
        {"$limit": int(limit)},
    ]
    rows = list(_orders_col(db).aggregate(pipeline))
    return [
        BestSellingItem(
            menu_item_id=str(row["_id"]),
            name=row["name"],
            quantity_sold=int(row["quantity_sold"]),
            total_revenue=round(float(row["total_revenue"]), 2),
        )
        for row in rows
    ]
