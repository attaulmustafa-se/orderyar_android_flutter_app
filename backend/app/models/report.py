"""Pydantic schemas for sales report endpoints."""

from pydantic import BaseModel, Field


class SalesPeriodEntry(BaseModel):
    """Sales aggregation bucket for a day or month."""

    period: str
    order_count: int = Field(..., ge=0)
    revenue: float = Field(..., ge=0)


class SalesSeriesReport(BaseModel):
    """Daily or monthly sales series response."""

    granularity: str
    currency: str = "PKR"
    total_orders: int = Field(..., ge=0)
    total_revenue: float = Field(..., ge=0)
    entries: list[SalesPeriodEntry] = Field(default_factory=list)


class TotalOrdersReport(BaseModel):
    """Aggregate order volume, revenue, and breakdown by status."""

    currency: str = "PKR"
    total_orders: int = Field(..., ge=0)
    total_revenue: float = Field(..., ge=0)
    average_order_value: float = Field(..., ge=0)
    status_breakdown: dict[str, int] = Field(default_factory=dict)


class BestSellingItem(BaseModel):
    """Top-selling menu item aggregated across orders."""

    menu_item_id: str
    name: str
    quantity_sold: int = Field(..., ge=0)
    total_revenue: float = Field(..., ge=0)
