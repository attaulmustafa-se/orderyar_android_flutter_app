"""Official executive PDF sales report generator with predictive analytics,
customer/AI issue audits, order location intelligence, and report history.

Uses pure-Python ReportLab (`platypus` + `reportlab.graphics`) for crisp vector
charts and clean structured tables (no flashy gimmicky boxes).
"""

from __future__ import annotations

from collections import Counter
from datetime import datetime, timedelta, timezone
import io
import json
import re
import secrets
from typing import Any
from xml.sax.saxutils import escape as xml_escape

from pymongo import DESCENDING
from pymongo.database import Database
from reportlab.graphics.charts.barcharts import VerticalBarChart
from reportlab.graphics.charts.legends import Legend
from reportlab.graphics.charts.piecharts import Pie
from reportlab.graphics.shapes import Drawing, Rect, String
from reportlab.lib import colors
from reportlab.lib.enums import TA_LEFT, TA_RIGHT
from reportlab.lib.pagesizes import A4
from reportlab.lib.styles import ParagraphStyle, getSampleStyleSheet
from reportlab.lib.units import mm
from reportlab.pdfgen.canvas import Canvas
from reportlab.platypus import (
    PageBreak,
    Paragraph,
    SimpleDocTemplate,
    Spacer,
    Table,
    TableStyle,
)

from app.core.config import settings
from app.core.database import get_database
from app.repositories import subscription_repo
from app.services import audit_service
from app.utils.constants import (
    CollectionName,
    DEFAULT_RESTAURANT_KEY,
    DEFAULT_RESTAURANT_NAME,
    OrderStatus,
)

# Clean editorial brand palette
ESPRESSO = colors.HexColor("#1B1714")
TERRACOTTA = colors.HexColor("#C84B28")
SAFFRON = colors.HexColor("#E89B3C")
FOREST = colors.HexColor("#235D3F")
SLATE_BLUE = colors.HexColor("#355C7D")
CRIMSON = colors.HexColor("#B42318")
CREAM = colors.HexColor("#FAF7F2")
ALT_ROW = colors.HexColor("#F5F0E8")
BORDER = colors.HexColor("#DDD5C9")
MUTED = colors.HexColor("#6E6259")
DARK_TEXT = colors.HexColor("#1F1A17")
WHITE = colors.white

PERIOD_CONFIG: dict[str, dict[str, Any]] = {
    "weekly": {"label": "Weekly (Last 7 Days)", "days": 7, "bucket": "day"},
    "monthly": {"label": "Monthly (Last 30 Days)", "days": 30, "bucket": "day"},
    "bimonthly": {"label": "Bimonthly (Last 60 Days)", "days": 60, "bucket": "week"},
    "yearly": {"label": "Yearly (Last 12 Months)", "days": 365, "bucket": "month"},
}

SOURCE_LABELS = {
    "ai_agent": "AI Assistant",
    "qr": "QR Table",
    "cart": "Cart Checkout",
}

PKT = timezone(timedelta(hours=5))

_ADDR_RE = re.compile(r"Delivery Address:\s*([^|]+)", re.IGNORECASE)
_SECTOR_RE = re.compile(r"\b([A-IG]-\d+(?:/\d+)?|DHA(?:\s*Phase\s*\d+)?|Bahria(?:\s*Town)?|Gulberg|Clifton|Model Town|Johar Town|Saddar|Blue Area|Rawalpindi|Islamabad|Lahore|Karachi)\b", re.IGNORECASE)


def _fmt_pkr(value: float) -> str:
    return f"Rs. {value:,.0f}"


def _short_pkr(value: float) -> str:
    if value >= 1_000_000:
        return f"{value / 1_000_000:.1f}M"
    if value >= 1_000:
        return f"{value / 1_000:.1f}k"
    return f"{value:.0f}"


def _extract_location(order: dict[str, Any]) -> str | None:
    """Extract normalized delivery area/sector or dine-in table zone from an order."""
    order_type = str(order.get("order_type") or "takeaway")
    notes = str(order.get("notes") or "")
    m = _ADDR_RE.search(notes)
    if m:
        raw_addr = m.group(1).strip()
        sec = _SECTOR_RE.search(raw_addr)
        if sec:
            return sec.group(1).strip()
        parts = [p.strip() for p in raw_addr.split(",") if p.strip()]
        return (parts[-1] if parts else raw_addr)[:48]
    if order.get("table_number"):
        return f"Dine-In · Table {order['table_number']}"
    if order_type == "dine_in":
        return "Dine-In (Unassigned Table)"
    if order_type == "takeaway":
        return "Takeaway Counter"
    return None


def _make_numbered_canvas(ref_id: str, restaurant_name: str, generated_pkt: str):
    class _NumberedCanvas(Canvas):
        def __init__(self, *args, **kwargs):
            super().__init__(*args, **kwargs)
            self._saved_page_states: list[dict[str, Any]] = []

        def showPage(self):
            self._saved_page_states.append(dict(self.__dict__))
            self._startPage()

        def save(self):
            page_count = len(self._saved_page_states)
            for state in self._saved_page_states:
                self.__dict__.update(state)
                self._draw_footer(page_count)
                super().showPage()
            super().save()

        def _draw_footer(self, page_count: int):
            width, _height = A4
            self.saveState()
            self.setStrokeColor(BORDER)
            self.setLineWidth(0.75)
            self.line(16 * mm, 13 * mm, width - 16 * mm, 13 * mm)
            self.setFont("Helvetica", 7.3)
            self.setFillColor(MUTED)
            self.drawString(
                16 * mm,
                9 * mm,
                f"{restaurant_name} · Official Analytics Report · Ref: {ref_id} · Generated {generated_pkt} PKT",
            )
            self.drawRightString(
                width - 16 * mm,
                9 * mm,
                f"Page {self._pageNumber} of {page_count}",
            )
            self.restoreState()

    return _NumberedCanvas


def collect_period_analytics(period: str, db: Database) -> dict[str, Any]:
    """Collect full verified MongoDB analytics for the selected period, including
    customer issues, AI agent issues, top order locations, and baseline forecasts.
    """
    norm = period.strip().lower()
    if norm not in PERIOD_CONFIG:
        norm = "monthly"
    cfg = PERIOD_CONFIG[norm]
    days = int(cfg["days"])

    now_utc = datetime.now(timezone.utc)
    since = (now_utc - timedelta(days=days - 1)).replace(
        hour=0, minute=0, second=0, microsecond=0
    )
    orders_col = db[CollectionName.ORDERS.value]
    all_orders = list(orders_col.find({"created_at": {"$gte": since}}).sort("created_at", 1))

    non_cancelled = [o for o in all_orders if o.get("status") != OrderStatus.CANCELLED.value]
    cancelled_count = sum(1 for o in all_orders if o.get("status") == OrderStatus.CANCELLED.value)
    completed_count = sum(1 for o in all_orders if o.get("status") == OrderStatus.COMPLETED.value)

    total_revenue = round(sum(float(o.get("total", 0.0)) for o in non_cancelled), 2)
    total_orders = len(non_cancelled)
    avg_order_value = round(total_revenue / total_orders, 2) if total_orders > 0 else 0.0
    total_all = len(all_orders)
    fulfillment_rate = round((completed_count / total_all) * 100.0, 1) if total_all > 0 else 0.0
    cancellation_rate = round((cancelled_count / total_all) * 100.0, 1) if total_all > 0 else 0.0

    # Status distribution
    status_counts = {s.value: 0 for s in OrderStatus}
    for o in all_orders:
        st = str(o.get("status", "Pending"))
        status_counts[st] = status_counts.get(st, 0) + 1

    # Channel breakdown
    source_stats: dict[str, dict[str, Any]] = {
        k: {"label": v, "count": 0, "revenue": 0.0} for k, v in SOURCE_LABELS.items()
    }
    for o in non_cancelled:
        src = str(o.get("source") or "cart")
        if src not in source_stats:
            src = "cart"
        source_stats[src]["count"] += 1
        source_stats[src]["revenue"] += float(o.get("total", 0.0))

    # Order type split & peak hour/day behavior
    type_counts: Counter[str] = Counter()
    hour_counts: Counter[int] = Counter()
    weekday_counts: Counter[str] = Counter()
    customer_order_counts: Counter[str] = Counter()
    location_stats: dict[str, dict[str, Any]] = {}

    for o in non_cancelled:
        otype = str(o.get("order_type") or "takeaway")
        type_counts[otype] += 1
        cid = str(o.get("customer_id") or (o.get("customer") or {}).get("email") or "guest")
        if cid != "guest":
            customer_order_counts[cid] += 1

        loc = _extract_location(o)
        if loc:
            lentry = location_stats.setdefault(loc, {"location": loc, "orders": 0, "revenue": 0.0})
            lentry["orders"] += 1
            lentry["revenue"] += float(o.get("total", 0.0))

        dt = o.get("created_at")
        if isinstance(dt, datetime):
            if dt.tzinfo is None:
                dt = dt.replace(tzinfo=timezone.utc)
            dt_pkt = dt.astimezone(PKT)
            hour_counts[dt_pkt.hour] += 1
            weekday_counts[dt_pkt.strftime("%A")] += 1

    top_locations = sorted(
        location_stats.values(), key=lambda x: (-x["orders"], -x["revenue"])
    )[:8]

    repeat_customers = sum(1 for _, cnt in customer_order_counts.items() if cnt >= 2)
    unique_customers = len(customer_order_counts)
    repeat_rate = round((repeat_customers / unique_customers) * 100.0, 1) if unique_customers > 0 else 0.0
    peak_hour = (
        f"{hour_counts.most_common(1)[0][0]:02d}:00–{(hour_counts.most_common(1)[0][0] + 1) % 24:02d}:00 PKT"
        if hour_counts
        else "N/A"
    )
    peak_day = weekday_counts.most_common(1)[0][0] if weekday_counts else "N/A"

    # Bucketed revenue series
    buckets: dict[str, dict[str, Any]] = {}
    daily_rev_map: dict[str, float] = {}
    for o in non_cancelled:
        dt = o.get("created_at")
        if not isinstance(dt, datetime):
            continue
        if dt.tzinfo is None:
            dt = dt.replace(tzinfo=timezone.utc)
        dt_pkt = dt.astimezone(PKT)
        day_key = dt_pkt.strftime("%Y-%m-%d")
        daily_rev_map[day_key] = daily_rev_map.get(day_key, 0.0) + float(o.get("total", 0.0))

        if cfg["bucket"] == "day":
            key = day_key
            short_label = dt_pkt.strftime("%b %d")
        elif cfg["bucket"] == "week":
            iso_year, iso_week, _ = dt_pkt.isocalendar()
            key = f"{iso_year}-W{iso_week:02d}"
            short_label = f"W{iso_week:02d}"
        else:
            key = dt_pkt.strftime("%Y-%m")
            short_label = dt_pkt.strftime("%b %y")
        entry = buckets.setdefault(key, {"key": key, "label": short_label, "orders": 0, "revenue": 0.0})
        entry["orders"] += 1
        entry["revenue"] += float(o.get("total", 0.0))

    series = sorted(buckets.values(), key=lambda x: x["key"])

    # Best-selling dishes
    dish_map: dict[str, dict[str, Any]] = {}
    for o in non_cancelled:
        for line in o.get("items", []):
            key = str(line.get("menu_item_id") or line.get("name"))
            entry = dish_map.setdefault(
                key, {"name": line.get("name", "Dish"), "qty": 0, "revenue": 0.0}
            )
            entry["qty"] += int(line.get("quantity", 0))
            entry["revenue"] += float(line.get("line_total", 0.0))
    top_dishes = sorted(dish_map.values(), key=lambda d: (-d["qty"], -d["revenue"]))[:10]

    # Customer Issues (from order feedback in period + cancellation requests)
    fb_col = db[CollectionName.FEEDBACK.value]
    order_fb = list(fb_col.find({"feedback_type": "order", "created_at": {"$gte": since}}).sort("created_at", DESCENDING))
    avg_order_rating = (
        round(sum(int(f.get("rating", 0)) for f in order_fb) / len(order_fb), 2)
        if order_fb
        else None
    )
    low_order_fb = [f for f in order_fb if int(f.get("rating", 5)) <= 3]
    customer_issues: list[dict[str, Any]] = [
        {
            "order_number": f.get("order_number") or "Order",
            "customer_name": f.get("customer_name") or "Customer",
            "rating": int(f.get("rating", 0)),
            "comment": str(f.get("comment") or "Low rating recorded (no comment provided)").strip()[:160],
        }
        for f in low_order_fb[:8]
    ]

    cancel_col = db[CollectionName.CANCELLATION_REQUESTS.value]
    cancels_in_period = list(cancel_col.find({"created_at": {"$gte": since}}))
    cancel_reasons = Counter(
        str(c.get("reason") or "Unspecified").strip() for c in cancels_in_period
    ).most_common(5)

    # AI Agent Issues (from ai_chat feedback in period)
    ai_fb = list(fb_col.find({"feedback_type": "ai_chat", "created_at": {"$gte": since}}).sort("created_at", DESCENDING))
    ai_helpful = sum(1 for f in ai_fb if f.get("helpful") is True)
    ai_unhelpful = sum(1 for f in ai_fb if f.get("helpful") is False)
    ai_satisfaction = (
        round((ai_helpful / len(ai_fb)) * 100.0, 1) if ai_fb else None
    )
    ai_issues: list[dict[str, Any]] = [
        {
            "customer_name": f.get("customer_name") or "Customer",
            "snippet": str(f.get("message_snippet") or "").strip()[:100],
            "comment": str(f.get("comment") or "Marked response as not helpful").strip()[:140],
        }
        for f in ai_fb
        if f.get("helpful") is False
    ][:8]

    # Deterministic predictive baseline (always calculated from real DB numbers)
    active_days = max(1, len(daily_rev_map))
    daily_avg_rev = round(total_revenue / active_days, 2)
    full_window_daily_avg = round(total_revenue / max(1, days), 2)
    # Blend recent 3-day pace vs active day average when enough history exists
    sorted_days = sorted(daily_rev_map.items())
    if len(sorted_days) >= 4:
        recent_avg = sum(v for _, v in sorted_days[-3:]) / 3.0
        tomorrow_est = round((recent_avg * 0.6 + daily_avg_rev * 0.4), 0)
    else:
        tomorrow_est = round(daily_avg_rev, 0)
    next_week_est = round(tomorrow_est * 7, 0)

    demand_forecast = [
        {
            "dish": d["name"],
            "period_qty": d["qty"],
            "next_7d_portions": max(1, round((d["qty"] / max(1, days)) * 7 * 1.05)),
        }
        for d in top_dishes[:6]
    ]

    anomalies: list[str] = []
    if len(sorted_days) >= 3 and daily_avg_rev > 0:
        for dkey, rev in sorted_days:
            if rev < daily_avg_rev * 0.55:
                anomalies.append(f"Sales dip on {dkey}: {_fmt_pkr(rev)} (>{round((1 - rev/daily_avg_rev)*100)}% below active-day avg {_fmt_pkr(daily_avg_rev)}).")
    if cancellation_rate >= 15.0 and total_all >= 3:
        anomalies.append(f"Elevated cancellation rate: {cancellation_rate:.1f}% ({cancelled_count} of {total_all} orders).")
    if low_order_fb:
        anomalies.append(f"{len(low_order_fb)} low-rated order review(s) (≤ 3★) detected in this period.")
    if ai_unhelpful > 0:
        anomalies.append(f"{ai_unhelpful} unhelpful AI assistant rating(s) logged in this period.")
    if not anomalies:
        anomalies.append("No major revenue drops, cancellation spikes, or service anomalies detected in this period.")

    sub = subscription_repo.get_subscription(DEFAULT_RESTAURANT_KEY, db=db)
    restaurant_name = sub["restaurant_name"] if sub else DEFAULT_RESTAURANT_NAME

    return {
        "period": norm,
        "period_label": cfg["label"],
        "days": days,
        "since": since.astimezone(PKT),
        "until": now_utc.astimezone(PKT),
        "restaurant_name": restaurant_name,
        "total_revenue": total_revenue,
        "total_orders": total_orders,
        "total_all": total_all,
        "completed_count": completed_count,
        "cancelled_count": cancelled_count,
        "avg_order_value": avg_order_value,
        "fulfillment_rate": fulfillment_rate,
        "cancellation_rate": cancellation_rate,
        "status_counts": status_counts,
        "source_stats": source_stats,
        "order_type_counts": dict(type_counts),
        "peak_hour": peak_hour,
        "peak_day": peak_day,
        "unique_customers": unique_customers,
        "repeat_customers": repeat_customers,
        "repeat_rate": repeat_rate,
        "top_locations": top_locations,
        "series": series,
        "top_dishes": top_dishes,
        "avg_order_rating": avg_order_rating,
        "order_feedback_count": len(order_fb),
        "customer_issues": customer_issues,
        "cancel_reasons": cancel_reasons,
        "ai_feedback_count": len(ai_fb),
        "ai_helpful_count": ai_helpful,
        "ai_unhelpful_count": ai_unhelpful,
        "ai_satisfaction": ai_satisfaction,
        "ai_issues": ai_issues,
        "baseline_forecast": {
            "tomorrow_pkr": tomorrow_est,
            "next_7d_pkr": next_week_est,
            "daily_active_avg_pkr": daily_avg_rev,
            "window_daily_avg_pkr": full_window_daily_avg,
            "active_days": active_days,
        },
        "demand_forecast": demand_forecast,
        "anomalies": anomalies,
    }


def _build_revenue_chart(series: list[dict[str, Any]], width: float = 505, height: float = 175) -> Drawing:
    drawing = Drawing(width, height)
    drawing.add(Rect(0, 0, width, height, fillColor=CREAM, strokeColor=BORDER, strokeWidth=0.6, rx=5, ry=5))
    drawing.add(String(14, height - 16, "Revenue Trend (PKR)", fontName="Helvetica-Bold", fontSize=10, fillColor=DARK_TEXT))
    if not series:
        drawing.add(String(width / 2, height / 2 - 5, "No non-cancelled orders recorded in this period.", fontName="Helvetica-Oblique", fontSize=9, fillColor=MUTED, textAnchor="middle"))
        return drawing

    visible = series[-14:]
    values = [round(s["revenue"], 2) for s in visible]
    labels = [s["label"] for s in visible]
    max_val = max(values) if values else 100.0
    step = max(100.0, round(max_val / 4.0, -2))
    value_max = max(step * 4, max_val * 1.15)

    chart = VerticalBarChart()
    chart.x = 50
    chart.y = 32
    chart.width = width - 68
    chart.height = height - 62
    chart.data = [values]
    chart.bars[0].fillColor = TERRACOTTA
    chart.bars[0].strokeColor = TERRACOTTA
    chart.barWidth = min(22, max(6, (chart.width / max(len(values), 1)) * 0.55))
    chart.categoryAxis.categoryNames = labels
    chart.categoryAxis.labels.fontName = "Helvetica"
    chart.categoryAxis.labels.fontSize = 6.5 if len(labels) > 8 else 7.5
    chart.categoryAxis.labels.fillColor = MUTED
    if len(labels) > 9:
        chart.categoryAxis.labels.angle = 30
        chart.categoryAxis.labels.boxAnchor = "ne"
    chart.valueAxis.valueMin = 0
    chart.valueAxis.valueMax = value_max
    chart.valueAxis.valueStep = value_max / 4
    chart.valueAxis.labels.fontName = "Helvetica"
    chart.valueAxis.labels.fontSize = 7
    chart.valueAxis.labels.fillColor = MUTED
    chart.valueAxis.labelTextFormat = _short_pkr
    chart.valueAxis.visibleGrid = 1
    chart.valueAxis.gridStrokeColor = BORDER
    chart.valueAxis.gridStrokeWidth = 0.5
    chart.categoryAxis.strokeColor = BORDER
    chart.valueAxis.strokeColor = BORDER
    drawing.add(chart)
    return drawing


def _build_source_pie_chart(source_stats: dict[str, dict[str, Any]], width: float = 246, height: float = 165) -> Drawing:
    drawing = Drawing(width, height)
    drawing.add(Rect(0, 0, width, height, fillColor=CREAM, strokeColor=BORDER, strokeWidth=0.6, rx=5, ry=5))
    drawing.add(String(12, height - 16, "Orders by Channel", fontName="Helvetica-Bold", fontSize=9.5, fillColor=DARK_TEXT))
    active = [v for v in source_stats.values() if v["count"] > 0]
    if not active:
        drawing.add(String(width / 2, height / 2 - 4, "No orders yet.", fontName="Helvetica-Oblique", fontSize=8.5, fillColor=MUTED, textAnchor="middle"))
        return drawing

    palette = [TERRACOTTA, FOREST, SLATE_BLUE]
    total = sum(v["count"] for v in active)
    pie = Pie()
    pie.x = 20
    pie.y = 32
    pie.width = 92
    pie.height = 92
    pie.data = [v["count"] for v in active]
    pie.slices.strokeColor = WHITE
    pie.slices.strokeWidth = 1.0
    for idx in range(len(active)):
        pie.slices[idx].fillColor = palette[idx % len(palette)]
    drawing.add(pie)

    legend = Legend()
    legend.x = 124
    legend.y = 104
    legend.deltax = 0
    legend.deltay = 17
    legend.fontName = "Helvetica"
    legend.fontSize = 7.5
    legend.boxAnchor = "nw"
    legend.columnMaximum = 4
    legend.colorNamePairs = [
        (palette[idx % len(palette)], f"{v['label']}: {v['count']} ({(v['count'] / total) * 100:.0f}%)")
        for idx, v in enumerate(active)
    ]
    drawing.add(legend)
    return drawing


def _build_status_bar_chart(status_counts: dict[str, int], width: float = 246, height: float = 165) -> Drawing:
    drawing = Drawing(width, height)
    drawing.add(Rect(0, 0, width, height, fillColor=CREAM, strokeColor=BORDER, strokeWidth=0.6, rx=5, ry=5))
    drawing.add(String(12, height - 16, "Order Status Distribution", fontName="Helvetica-Bold", fontSize=9.5, fillColor=DARK_TEXT))
    statuses = [s.value for s in OrderStatus]
    values = [int(status_counts.get(st, 0)) for st in statuses]
    max_val = max(values) if values else 1
    if max_val == 0:
        drawing.add(String(width / 2, height / 2 - 4, "No orders yet.", fontName="Helvetica-Oblique", fontSize=8.5, fillColor=MUTED, textAnchor="middle"))
        return drawing

    chart = VerticalBarChart()
    chart.x = 30
    chart.y = 32
    chart.width = width - 46
    chart.height = height - 62
    chart.data = [values]
    bar_colors = [SAFFRON, TERRACOTTA, FOREST, ESPRESSO, CRIMSON]
    for idx, clr in enumerate(bar_colors):
        chart.bars[(0, idx)].fillColor = clr
        chart.bars[(0, idx)].strokeColor = clr
    chart.categoryAxis.categoryNames = ["Pend.", "Prep.", "Ready", "Done", "Canc."]
    chart.categoryAxis.labels.fontName = "Helvetica"
    chart.categoryAxis.labels.fontSize = 7
    chart.categoryAxis.labels.fillColor = MUTED
    chart.valueAxis.valueMin = 0
    chart.valueAxis.valueMax = max(4, int(max_val * 1.25))
    chart.valueAxis.valueStep = max(1, round(chart.valueAxis.valueMax / 4))
    chart.valueAxis.labels.fontName = "Helvetica"
    chart.valueAxis.labels.fontSize = 7
    chart.valueAxis.labels.fillColor = MUTED
    chart.valueAxis.visibleGrid = 1
    chart.valueAxis.gridStrokeColor = BORDER
    chart.valueAxis.gridStrokeWidth = 0.5
    chart.categoryAxis.strokeColor = BORDER
    chart.valueAxis.strokeColor = BORDER
    drawing.add(chart)
    return drawing


def _deterministic_intelligence(data: dict[str, Any]) -> dict[str, str]:
    """Structured executive intelligence grounded strictly on verified MongoDB metrics."""
    bf = data["baseline_forecast"]
    sales_pred = (
        f"Projected next-day sales: {_fmt_pkr(bf['tomorrow_pkr'])}; projected next-7-day revenue: "
        f"{_fmt_pkr(bf['next_7d_pkr'])}. Derived from {bf['active_days']} active order day(s) "
        f"(active-day average {_fmt_pkr(bf['daily_active_avg_pkr'])}; full-window daily average {_fmt_pkr(bf['window_daily_avg_pkr'])})."
    )
    if data["demand_forecast"]:
        parts = [f"{d['dish']}: ~{d['next_7d_portions']} portions" for d in data["demand_forecast"][:5]]
        demand = "Estimated 7-day preparation demand (includes 5% buffer): " + "; ".join(parts) + "."
    else:
        demand = "Insufficient item-level order history in this period to project portion demand."

    if data["top_dishes"]:
        top = data["top_dishes"][0]
        second = f" and bundle with {data['top_dishes'][1]['name']}" if len(data["top_dishes"]) > 1 else ""
        recs = (
            f"Feature {top['name']} ({top['qty']} sold, {_fmt_pkr(top['revenue'])}) on the Home Hero Banner{second}. "
            f"Consider targeted 10–15% percentage sales on slower items during off-peak hours."
        )
    else:
        recs = "Run an introductory combo deal or voucher campaign to stimulate initial order volume."

    anoms = " ".join(data["anomalies"])

    type_parts = [f"{k.replace('_', ' ').title()}: {v}" for k, v in data["order_type_counts"].items()]
    type_str = ", ".join(type_parts) if type_parts else "No orders"
    top_loc = data["top_locations"][0]["location"] if data["top_locations"] else "N/A"
    behavior = (
        f"Order mix — {type_str}. Peak demand hour: {data['peak_hour']}; busiest day: {data['peak_day']}. "
        f"Top zone: {top_loc}. Repeat customers: {data['repeat_customers']} of {data['unique_customers']} ({data['repeat_rate']:.1f}%)."
    )
    return {
        "executive_summary": (
            f"{data['restaurant_name']} recorded {_fmt_pkr(data['total_revenue'])} across {data['total_orders']} non-cancelled order(s) "
            f"in {data['period_label']} (AOV {_fmt_pkr(data['avg_order_value'])}, fulfillment {data['fulfillment_rate']:.1f}%)."
        ),
        "sales_prediction": sales_pred,
        "demand_forecast": demand,
        "smart_recommendations": recs,
        "anomaly_detection": anoms,
        "customer_behavior": behavior,
        "source": "deterministic",
    }


def _generate_detailed_ai_analysis(data: dict[str, Any]) -> dict[str, str]:
    """Generate detailed, sober, data-backed analyst sections using Gemini (strict fallback)."""
    fallback = _deterministic_intelligence(data)
    if not settings.gemini_api_key or not settings.gemini_api_key.strip():
        return fallback
    try:
        from google.genai import types
        from app.agent.gemini_client import get_gemini_client

        facts = {
            "restaurant_name": data["restaurant_name"],
            "period_label": data["period_label"],
            "total_revenue_pkr": data["total_revenue"],
            "non_cancelled_orders": data["total_orders"],
            "cancelled_orders": data["cancelled_count"],
            "cancellation_rate_percent": data["cancellation_rate"],
            "fulfillment_rate_percent": data["fulfillment_rate"],
            "average_order_value_pkr": data["avg_order_value"],
            "baseline_forecast": data["baseline_forecast"],
            "demand_forecast_next_7d": data["demand_forecast"],
            "top_dishes": data["top_dishes"][:8],
            "top_locations": data["top_locations"][:5],
            "order_type_mix": data["order_type_counts"],
            "peak_hour": data["peak_hour"],
            "peak_day": data["peak_day"],
            "repeat_rate_percent": data["repeat_rate"],
            "avg_order_rating": data["avg_order_rating"],
            "customer_issues_count": len(data["customer_issues"]),
            "customer_issues": data["customer_issues"][:5],
            "cancellation_reasons": data["cancel_reasons"],
            "ai_satisfaction_percent": data["ai_satisfaction"],
            "ai_unhelpful_count": data["ai_unhelpful_count"],
            "ai_issues": data["ai_issues"][:5],
            "detected_anomalies": data["anomalies"],
        }
        prompt = (
            "You are a senior restaurant operations & financial analyst writing detailed, formal sections for an official PDF report.\n"
            "TONE: Analytical, precise, business-grade prose. No emojis, no hype, no fluff.\n"
            "STRICT RULE: Use ONLY numbers, dish names, locations, ratings, and comments present in the JSON below. Never fabricate figures.\n"
            "Return STRICT JSON with EXACT keys (each value 2-4 crisp sentences):\n"
            '  "executive_summary": overall performance + key risk/opportunity\n'
            '  "sales_prediction": tomorrow & next-week PKR projections referencing baseline_forecast\n'
            '  "demand_forecast": expected 7-day portion prep quantities per top dish\n'
            '  "smart_recommendations": specific dishes to promote/bundle, operational fixes for customer/AI issues\n'
            '  "anomaly_detection": unusual drops, cancellation spikes, low-rating patterns, or AI misses\n'
            '  "customer_behavior": fulfillment preference, peak time, top order zones, repeat guest trends\n\n'
            f"VERIFIED_ANALYTICS_JSON:\n{json.dumps(facts, ensure_ascii=True)}"
        )
        client = get_gemini_client()
        response = client.models.generate_content(
            model=settings.gemini_model,
            contents=prompt,
            config=types.GenerateContentConfig(
                response_mime_type="application/json",
                temperature=0.2,
                max_output_tokens=1100,
            ),
        )
        parsed = json.loads((response.text or "").strip())
        out = dict(fallback)
        for key in (
            "executive_summary",
            "sales_prediction",
            "demand_forecast",
            "smart_recommendations",
            "anomaly_detection",
            "customer_behavior",
        ):
            val = str(parsed.get(key) or "").strip()
            if val:
                out[key] = val
        out["source"] = "gemini"
        return out
    except Exception:
        return fallback


def save_report_history(
    *,
    ref_id: str,
    data: dict[str, Any],
    intelligence: dict[str, str],
    admin_user: dict[str, Any] | None,
    db: Database,
) -> dict[str, Any]:
    """Save compact structured report summary to MongoDB so the Admin AI Analyst
    can compare trends across earlier generated reports."""
    doc: dict[str, Any] = {
        "ref_id": ref_id,
        "period": data["period"],
        "period_label": data["period_label"],
        "window_start": data["since"].isoformat(),
        "window_end": data["until"].isoformat(),
        "total_revenue": data["total_revenue"],
        "total_orders": data["total_orders"],
        "cancelled_count": data["cancelled_count"],
        "cancellation_rate": data["cancellation_rate"],
        "fulfillment_rate": data["fulfillment_rate"],
        "avg_order_value": data["avg_order_value"],
        "avg_order_rating": data["avg_order_rating"],
        "customer_issue_count": len(data["customer_issues"]),
        "ai_issue_count": len(data["ai_issues"]),
        "top_locations": data["top_locations"][:5],
        "top_dishes": data["top_dishes"][:5],
        "baseline_forecast": data["baseline_forecast"],
        "executive_summary": intelligence.get("executive_summary", ""),
        "analysis_source": intelligence.get("source", "deterministic"),
        "generated_by": admin_user.get("name", "Admin") if admin_user else "System",
        "created_at": datetime.now(timezone.utc),
    }
    res = db[CollectionName.REPORT_HISTORY.value].insert_one(doc)
    doc["_id"] = res.inserted_id
    return doc


def list_report_history(*, limit: int = 20, db: Database | None = None) -> list[dict[str, Any]]:
    target = db if db is not None else get_database()
    docs = list(
        target[CollectionName.REPORT_HISTORY.value]
        .find()
        .sort("created_at", DESCENDING)
        .limit(limit)
    )
    out: list[dict[str, Any]] = []
    for d in docs:
        out.append(
            {
                "id": str(d["_id"]),
                "ref_id": d.get("ref_id"),
                "period": d.get("period"),
                "period_label": d.get("period_label"),
                "total_revenue": float(d.get("total_revenue", 0.0)),
                "total_orders": int(d.get("total_orders", 0)),
                "cancelled_count": int(d.get("cancelled_count", 0)),
                "avg_order_value": float(d.get("avg_order_value", 0.0)),
                "avg_order_rating": d.get("avg_order_rating"),
                "customer_issue_count": int(d.get("customer_issue_count", 0)),
                "ai_issue_count": int(d.get("ai_issue_count", 0)),
                "executive_summary": d.get("executive_summary", ""),
                "analysis_source": d.get("analysis_source", "deterministic"),
                "generated_by": d.get("generated_by", "Admin"),
                "created_at": d["created_at"].isoformat() if isinstance(d.get("created_at"), datetime) else str(d.get("created_at")),
            }
        )
    return out


def generate_sales_report_pdf(
    *,
    period: str = "monthly",
    include_ai: bool = True,
    admin_user: dict[str, Any] | None = None,
    db: Database | None = None,
) -> tuple[bytes, str]:
    """Generate an official 3-page branded PDF analytics report with clean tables,
    vector charts, customer/AI issues, top order locations, and detailed forecasts."""
    target_db = db if db is not None else get_database()
    data = collect_period_analytics(period, target_db)
    intelligence = _generate_detailed_ai_analysis(data) if include_ai else _deterministic_intelligence(data)

    now_pkt = datetime.now(PKT)
    ref_id = f"OY-RPT-{now_pkt.strftime('%Y%m%d')}-{secrets.token_hex(2).upper()}"
    generated_str = now_pkt.strftime("%b %d, %Y %I:%M %p")
    filename = f"orderyar-sales-report-{data['period']}-{now_pkt.strftime('%Y-%m-%d')}.pdf"

    save_report_history(
        ref_id=ref_id,
        data=data,
        intelligence=intelligence,
        admin_user=admin_user,
        db=target_db,
    )
    audit_service.log_event(
        module="reports",
        action="report.pdf_generated",
        summary=f"Generated PDF report {ref_id} ({data['period_label']}, {_fmt_pkr(data['total_revenue'])})",
        actor=admin_user,
        entity_type="report",
        entity_id=ref_id,
        db=target_db,
    )

    buf = io.BytesIO()
    doc = SimpleDocTemplate(
        buf,
        pagesize=A4,
        leftMargin=16 * mm,
        rightMargin=16 * mm,
        topMargin=14 * mm,
        bottomMargin=19 * mm,
        title=f"Orderyar Sales Report ({data['period_label']})",
        author="Orderyar Analytics",
    )

    styles = getSampleStyleSheet()
    s_section = ParagraphStyle("Section", parent=styles["Heading2"], fontName="Helvetica-Bold", fontSize=10.5, textColor=ESPRESSO, spaceBefore=6, spaceAfter=4)
    s_body = ParagraphStyle("Body", parent=styles["Normal"], fontName="Helvetica", fontSize=8.2, textColor=DARK_TEXT, leading=12)
    s_cell = ParagraphStyle("Cell", parent=styles["Normal"], fontName="Helvetica", fontSize=7.9, textColor=DARK_TEXT, leading=10.8)
    s_cell_bold = ParagraphStyle("CellB", parent=styles["Normal"], fontName="Helvetica-Bold", fontSize=8.1, textColor=ESPRESSO, leading=10.8)
    s_kpi_label = ParagraphStyle("KpiLabel", parent=styles["Normal"], fontName="Helvetica-Bold", fontSize=6.8, textColor=MUTED, alignment=TA_LEFT)
    s_kpi_val = ParagraphStyle("KpiVal", parent=styles["Normal"], fontName="Helvetica-Bold", fontSize=13.5, textColor=ESPRESSO, leading=16, spaceBefore=2)
    s_kpi_sub = ParagraphStyle("KpiSub", parent=styles["Normal"], fontName="Helvetica", fontSize=6.8, textColor=MUTED, spaceBefore=2)

    story: list[Any] = []

    # ==================== PAGE 1: EXECUTIVE OVERVIEW & CHARTS ====================
    header_html_left = Paragraph(
        f"<font color='#F4A261' size='7.8'><b>ORDERYAR · OFFICIAL ANALYTICS &amp; OPERATIONS REPORT</b></font><br/>"
        f"<font color='#FFFFFF' size='16.5'><b>{xml_escape(data['restaurant_name'])}</b></font><br/>"
        f"<font color='#CFC6BC' size='8.8'>{xml_escape(data['period_label'])}</font>",
        ParagraphStyle("HdrL", leading=18, textColor=WHITE),
    )
    header_html_right = Paragraph(
        f"<font color='#CFC6BC' size='7.3'><b>REF:</b> {ref_id}<br/>"
        f"<b>WINDOW:</b> {data['since'].strftime('%b %d, %Y')} – {data['until'].strftime('%b %d, %Y')}<br/>"
        f"<b>GENERATED:</b> {generated_str} PKT<br/>"
        f"<b>CURRENCY:</b> {settings.default_currency}</font>",
        ParagraphStyle("HdrR", leading=10.8, alignment=TA_RIGHT, textColor=WHITE),
    )
    header_tbl = Table([[header_html_left, header_html_right]], colWidths=[116 * mm, 62 * mm])
    header_tbl.setStyle(
        TableStyle(
            [
                ("BACKGROUND", (0, 0), (-1, -1), ESPRESSO),
                ("VALIGN", (0, 0), (-1, -1), "MIDDLE"),
                ("LEFTPADDING", (0, 0), (-1, -1), 13),
                ("RIGHTPADDING", (0, 0), (-1, -1), 13),
                ("TOPPADDING", (0, 0), (-1, -1), 12),
                ("BOTTOMPADDING", (0, 0), (-1, -1), 12),
                ("LINEBELOW", (0, 0), (-1, -1), 3, TERRACOTTA),
            ]
        )
    )
    story.append(header_tbl)
    story.append(Spacer(1, 9))

    rating_label = f"{data['avg_order_rating']:.1f} / 5" if data["avg_order_rating"] is not None else "N/A"
    kpis = [
        ("TOTAL REVENUE", _fmt_pkr(data["total_revenue"]), f"{data['total_orders']} non-cancelled orders"),
        ("AVG. ORDER VALUE", _fmt_pkr(data["avg_order_value"]), f"{data['cancelled_count']} cancelled ({data['cancellation_rate']:.1f}%)"),
        ("FULFILLMENT RATE", f"{data['fulfillment_rate']:.1f}%", f"{data['completed_count']} completed"),
        ("CUSTOMER & AI HEALTH", rating_label, f"{len(data['customer_issues'])} order issues · {len(data['ai_issues'])} AI misses"),
    ]
    kpi_cells = [[Paragraph(lbl, s_kpi_label), Paragraph(val, s_kpi_val), Paragraph(sub, s_kpi_sub)] for lbl, val, sub in kpis]
    kpi_tbl = Table([kpi_cells], colWidths=[44.5 * mm] * 4)
    kpi_tbl.setStyle(
        TableStyle(
            [
                ("BACKGROUND", (0, 0), (-1, -1), CREAM),
                ("BOX", (0, 0), (0, 0), 0.7, BORDER),
                ("BOX", (1, 0), (1, 0), 0.7, BORDER),
                ("BOX", (2, 0), (2, 0), 0.7, BORDER),
                ("BOX", (3, 0), (3, 0), 0.7, BORDER),
                ("LINEABOVE", (0, 0), (0, 0), 2.5, TERRACOTTA),
                ("LINEABOVE", (1, 0), (1, 0), 2.5, ESPRESSO),
                ("LINEABOVE", (2, 0), (2, 0), 2.5, FOREST),
                ("LINEABOVE", (3, 0), (3, 0), 2.5, SAFFRON),
                ("LEFTPADDING", (0, 0), (-1, -1), 8),
                ("RIGHTPADDING", (0, 0), (-1, -1), 7),
                ("TOPPADDING", (0, 0), (-1, -1), 8),
                ("BOTTOMPADDING", (0, 0), (-1, -1), 8),
                ("VALIGN", (0, 0), (-1, -1), "TOP"),
            ]
        )
    )
    story.append(kpi_tbl)
    story.append(Spacer(1, 8))

    story.append(Paragraph("Revenue Performance Trend", s_section))
    story.append(_build_revenue_chart(data["series"], width=178 * mm, height=62 * mm))
    story.append(Spacer(1, 8))

    story.append(Paragraph("Channel & Fulfillment Breakdown", s_section))
    charts_row = Table(
        [[
            _build_source_pie_chart(data["source_stats"], width=87 * mm, height=58 * mm),
            _build_status_bar_chart(data["status_counts"], width=87 * mm, height=58 * mm),
        ]],
        colWidths=[89 * mm, 89 * mm],
    )
    charts_row.setStyle(TableStyle([("LEFTPADDING", (0, 0), (-1, -1), 0), ("RIGHTPADDING", (0, 0), (-1, -1), 0), ("TOPPADDING", (0, 0), (-1, -1), 0), ("BOTTOMPADDING", (0, 0), (-1, -1), 0)]))
    story.append(charts_row)
    story.append(Spacer(1, 9))

    # Clean formal Executive Summary (no purple flashy box)
    summary_source = "Gemini Analyst (verified MongoDB data)" if intelligence["source"] == "gemini" else "Deterministic DB Summary"
    exec_tbl = Table(
        [[Paragraph(
            f"<b>EXECUTIVE SUMMARY</b><br/>"
            f"{xml_escape(intelligence['executive_summary'])}<br/>"
            f"<font size='7' color='#6E6259'><i>Source: {summary_source}. Saved to Report History as {ref_id}.</i></font>",
            ParagraphStyle("Exec", fontName="Helvetica", fontSize=8.3, textColor=DARK_TEXT, leading=12.5),
        )]],
        colWidths=[178 * mm],
    )
    exec_tbl.setStyle(
        TableStyle(
            [
                ("BACKGROUND", (0, 0), (-1, -1), CREAM),
                ("LINEBEFORE", (0, 0), (0, -1), 3, ESPRESSO),
                ("BOX", (0, 0), (-1, -1), 0.5, BORDER),
                ("LEFTPADDING", (0, 0), (-1, -1), 11),
                ("RIGHTPADDING", (0, 0), (-1, -1), 11),
                ("TOPPADDING", (0, 0), (-1, -1), 8),
                ("BOTTOMPADDING", (0, 0), (-1, -1), 8),
            ]
        )
    )
    story.append(exec_tbl)

    # ==================== PAGE 2: SALES, DISHES, CHANNELS & LOCATIONS ====================
    story.append(PageBreak())

    story.append(Paragraph("Sales Breakdown by Period", s_section))
    rev_base = data["total_revenue"] if data["total_revenue"] > 0 else 1.0
    period_rows: list[list[Any]] = [["Period", "Orders", "Revenue (PKR)", "Share %"]]
    if data["series"]:
        for entry in data["series"]:
            period_rows.append([entry["label"], str(entry["orders"]), _fmt_pkr(entry["revenue"]), f"{(entry['revenue'] / rev_base) * 100.0:.1f}%"])
    else:
        period_rows.append(["No data recorded", "0", "Rs. 0", "0.0%"])
    period_rows.append(["TOTAL", str(data["total_orders"]), _fmt_pkr(data["total_revenue"]), "100.0%"])

    p_tbl = Table(period_rows, colWidths=[60 * mm, 32 * mm, 54 * mm, 32 * mm], repeatRows=1)
    p_tbl.setStyle(TableStyle([
        ("BACKGROUND", (0, 0), (-1, 0), ESPRESSO), ("TEXTCOLOR", (0, 0), (-1, 0), WHITE),
        ("FONTNAME", (0, 0), (-1, 0), "Helvetica-Bold"), ("FONTSIZE", (0, 0), (-1, -1), 8.2),
        ("ROWBACKGROUNDS", (0, 1), (-1, -2), [WHITE, CREAM]), ("BACKGROUND", (0, -1), (-1, -1), ALT_ROW),
        ("FONTNAME", (0, -1), (-1, -1), "Helvetica-Bold"), ("ALIGN", (1, 0), (-1, -1), "RIGHT"),
        ("GRID", (0, 0), (-1, -1), 0.4, BORDER), ("TOPPADDING", (0, 0), (-1, -1), 3.6),
        ("BOTTOMPADDING", (0, 0), (-1, -1), 3.6), ("LEFTPADDING", (0, 0), (-1, -1), 7), ("RIGHTPADDING", (0, 0), (-1, -1), 7),
    ]))
    story.append(p_tbl)
    story.append(Spacer(1, 7))

    story.append(Paragraph("Top 10 Best-Selling Dishes", s_section))
    dish_rows: list[list[Any]] = [["#", "Dish Name", "Qty Sold", "Revenue (PKR)", "Share %"]]
    if data["top_dishes"]:
        for idx, d in enumerate(data["top_dishes"], start=1):
            dish_rows.append([str(idx), d["name"], str(d["qty"]), _fmt_pkr(d["revenue"]), f"{(d['revenue'] / rev_base) * 100.0:.1f}%"])
    else:
        dish_rows.append(["—", "No items sold in this period", "0", "Rs. 0", "0.0%"])
    d_tbl = Table(dish_rows, colWidths=[12 * mm, 84 * mm, 24 * mm, 36 * mm, 22 * mm], repeatRows=1)
    d_tbl.setStyle(TableStyle([
        ("BACKGROUND", (0, 0), (-1, 0), TERRACOTTA), ("TEXTCOLOR", (0, 0), (-1, 0), WHITE),
        ("FONTNAME", (0, 0), (-1, 0), "Helvetica-Bold"), ("FONTSIZE", (0, 0), (-1, -1), 8.2),
        ("ROWBACKGROUNDS", (0, 1), (-1, -1), [WHITE, CREAM]), ("ALIGN", (0, 0), (0, -1), "CENTER"),
        ("ALIGN", (2, 0), (-1, -1), "RIGHT"), ("GRID", (0, 0), (-1, -1), 0.4, BORDER),
        ("TOPPADDING", (0, 0), (-1, -1), 3.5), ("BOTTOMPADDING", (0, 0), (-1, -1), 3.5),
        ("LEFTPADDING", (0, 0), (-1, -1), 6), ("RIGHTPADDING", (0, 0), (-1, -1), 6),
    ]))
    story.append(d_tbl)
    story.append(Spacer(1, 7))

    story.append(Paragraph("Order Channel Performance", s_section))
    tot_ord = data["total_orders"] if data["total_orders"] > 0 else 1
    ch_rows: list[list[Any]] = [["Channel", "Orders", "Revenue (PKR)", "Order Share %"]]
    for st in data["source_stats"].values():
        ch_rows.append([st["label"], str(st["count"]), _fmt_pkr(st["revenue"]), f"{(st['count'] / tot_ord) * 100.0:.1f}%" if data["total_orders"] > 0 else "0.0%"])
    c_tbl = Table(ch_rows, colWidths=[60 * mm, 32 * mm, 54 * mm, 32 * mm], repeatRows=1)
    c_tbl.setStyle(TableStyle([
        ("BACKGROUND", (0, 0), (-1, 0), ESPRESSO), ("TEXTCOLOR", (0, 0), (-1, 0), WHITE),
        ("FONTNAME", (0, 0), (-1, 0), "Helvetica-Bold"), ("FONTSIZE", (0, 0), (-1, -1), 8.2),
        ("ROWBACKGROUNDS", (0, 1), (-1, -1), [WHITE, CREAM]), ("ALIGN", (1, 0), (-1, -1), "RIGHT"),
        ("GRID", (0, 0), (-1, -1), 0.4, BORDER), ("TOPPADDING", (0, 0), (-1, -1), 3.6),
        ("BOTTOMPADDING", (0, 0), (-1, -1), 3.6), ("LEFTPADDING", (0, 0), (-1, -1), 7), ("RIGHTPADDING", (0, 0), (-1, -1), 7),
    ]))
    story.append(c_tbl)
    story.append(Spacer(1, 7))

    # Top Customer Order Locations / Delivery Zones
    story.append(Paragraph("Top Customer Order Locations & Zones", s_section))
    loc_rows: list[list[Any]] = [["Location / Zone", "Orders", "Revenue (PKR)", "Share %"]]
    if data["top_locations"]:
        for entry in data["top_locations"]:
            loc_rows.append([entry["location"], str(entry["orders"]), _fmt_pkr(entry["revenue"]), f"{(entry['orders'] / tot_ord) * 100.0:.1f}%"])
    else:
        loc_rows.append(["No delivery addresses or table zones recorded in this window", "0", "Rs. 0", "0.0%"])
    l_tbl = Table(loc_rows, colWidths=[80 * mm, 24 * mm, 44 * mm, 30 * mm], repeatRows=1)
    l_tbl.setStyle(TableStyle([
        ("BACKGROUND", (0, 0), (-1, 0), FOREST), ("TEXTCOLOR", (0, 0), (-1, 0), WHITE),
        ("FONTNAME", (0, 0), (-1, 0), "Helvetica-Bold"), ("FONTSIZE", (0, 0), (-1, -1), 8.1),
        ("ROWBACKGROUNDS", (0, 1), (-1, -1), [WHITE, CREAM]), ("ALIGN", (1, 0), (-1, -1), "RIGHT"),
        ("GRID", (0, 0), (-1, -1), 0.4, BORDER), ("TOPPADDING", (0, 0), (-1, -1), 3.5),
        ("BOTTOMPADDING", (0, 0), (-1, -1), 3.5), ("LEFTPADDING", (0, 0), (-1, -1), 7), ("RIGHTPADDING", (0, 0), (-1, -1), 7),
    ]))
    story.append(l_tbl)

    # ==================== PAGE 3: ISSUES AUDIT & DETAILED PREDICTIVE ANALYSIS ====================
    story.append(PageBreak())

    story.append(Paragraph("Customer Issues Audit (Order Feedback & Cancellations)", s_section))
    cust_rows: list[list[Any]] = [[
        Paragraph("<b>Order / Guest</b>", ParagraphStyle("Th", fontName="Helvetica-Bold", fontSize=7.8, textColor=WHITE)),
        Paragraph("<b>Rating</b>", ParagraphStyle("Th", fontName="Helvetica-Bold", fontSize=7.8, textColor=WHITE)),
        Paragraph("<b>Reported Issue / Comment</b>", ParagraphStyle("Th", fontName="Helvetica-Bold", fontSize=7.8, textColor=WHITE)),
    ]]
    if data["customer_issues"]:
        for ci in data["customer_issues"]:
            cust_rows.append([
                Paragraph(f"{xml_escape(ci['order_number'])}<br/><font color='#6E6259' size='7'>{xml_escape(ci['customer_name'])}</font>", s_cell),
                Paragraph(f"{ci['rating']} / 5", s_cell_bold),
                Paragraph(xml_escape(ci["comment"]), s_cell),
            ])
    else:
        cust_rows.append([Paragraph("—", s_cell), Paragraph("—", s_cell), Paragraph("No low-rated order feedback (≤ 3/5) reported during this period.", s_cell)])
    if data["cancel_reasons"]:
        reason_text = "; ".join(f"{r} ({cnt})" for r, cnt in data["cancel_reasons"])
        cust_rows.append([Paragraph("<b>Cancellations</b>", s_cell_bold), Paragraph(str(data["cancelled_count"]), s_cell_bold), Paragraph(f"Top reasons: {xml_escape(reason_text)}", s_cell)])

    ci_tbl = Table(cust_rows, colWidths=[42 * mm, 18 * mm, 118 * mm], repeatRows=1)
    ci_tbl.setStyle(TableStyle([
        ("BACKGROUND", (0, 0), (-1, 0), ESPRESSO), ("ROWBACKGROUNDS", (0, 1), (-1, -1), [WHITE, CREAM]),
        ("VALIGN", (0, 0), (-1, -1), "TOP"), ("GRID", (0, 0), (-1, -1), 0.4, BORDER),
        ("TOPPADDING", (0, 0), (-1, -1), 4), ("BOTTOMPADDING", (0, 0), (-1, -1), 4),
        ("LEFTPADDING", (0, 0), (-1, -1), 6), ("RIGHTPADDING", (0, 0), (-1, -1), 6),
    ]))
    story.append(ci_tbl)
    story.append(Spacer(1, 7))

    story.append(Paragraph("AI Assistant Quality & Issues Audit", s_section))
    ai_sat_str = f"{data['ai_satisfaction']:.1f}%" if data["ai_satisfaction"] is not None else "N/A"
    ai_summary_line = (
        f"Total ratings: {data['ai_feedback_count']} · Helpful: {data['ai_helpful_count']} · "
        f"Not helpful: {data['ai_unhelpful_count']} · Satisfaction: {ai_sat_str}"
    )
    story.append(Paragraph(ai_summary_line, s_body))
    story.append(Spacer(1, 3))

    ai_rows: list[list[Any]] = [[
        Paragraph("<b>Customer</b>", ParagraphStyle("Th2", fontName="Helvetica-Bold", fontSize=7.8, textColor=WHITE)),
        Paragraph("<b>AI Response Excerpt</b>", ParagraphStyle("Th2", fontName="Helvetica-Bold", fontSize=7.8, textColor=WHITE)),
        Paragraph("<b>Issue / Feedback Note</b>", ParagraphStyle("Th2", fontName="Helvetica-Bold", fontSize=7.8, textColor=WHITE)),
    ]]
    if data["ai_issues"]:
        for ai in data["ai_issues"]:
            ai_rows.append([
                Paragraph(xml_escape(ai["customer_name"]), s_cell),
                Paragraph(xml_escape(ai["snippet"] or "—"), s_cell),
                Paragraph(xml_escape(ai["comment"]), s_cell),
            ])
    else:
        ai_rows.append([Paragraph("—", s_cell), Paragraph("—", s_cell), Paragraph("No unhelpful AI assistant ratings recorded during this period.", s_cell)])
    ai_tbl = Table(ai_rows, colWidths=[34 * mm, 66 * mm, 78 * mm], repeatRows=1)
    ai_tbl.setStyle(TableStyle([
        ("BACKGROUND", (0, 0), (-1, 0), SLATE_BLUE), ("ROWBACKGROUNDS", (0, 1), (-1, -1), [WHITE, CREAM]),
        ("VALIGN", (0, 0), (-1, -1), "TOP"), ("GRID", (0, 0), (-1, -1), 0.4, BORDER),
        ("TOPPADDING", (0, 0), (-1, -1), 4), ("BOTTOMPADDING", (0, 0), (-1, -1), 4),
        ("LEFTPADDING", (0, 0), (-1, -1), 6), ("RIGHTPADDING", (0, 0), (-1, -1), 6),
    ]))
    story.append(ai_tbl)
    story.append(Spacer(1, 8))

    # Clean, detailed 5-pillar Predictive & Analytical Intelligence Table (NO gimmicky boxes)
    story.append(Paragraph("Predictive Analytics & Operational Intelligence", s_section))
    intel_rows: list[list[Any]] = [
        [
            Paragraph("<b>Analytical Area</b>", ParagraphStyle("Th3", fontName="Helvetica-Bold", fontSize=8, textColor=WHITE)),
            Paragraph("<b>Detailed Findings &amp; Basis (Verified Period Data)</b>", ParagraphStyle("Th3", fontName="Helvetica-Bold", fontSize=8, textColor=WHITE)),
        ],
        [Paragraph("Sales Prediction", s_cell_bold), Paragraph(xml_escape(intelligence["sales_prediction"]), s_cell)],
        [Paragraph("Demand Forecasting", s_cell_bold), Paragraph(xml_escape(intelligence["demand_forecast"]), s_cell)],
        [Paragraph("Smart Recommendations", s_cell_bold), Paragraph(xml_escape(intelligence["smart_recommendations"]), s_cell)],
        [Paragraph("Anomaly Detection", s_cell_bold), Paragraph(xml_escape(intelligence["anomaly_detection"]), s_cell)],
        [Paragraph("Customer Behavior", s_cell_bold), Paragraph(xml_escape(intelligence["customer_behavior"]), s_cell)],
    ]
    intel_tbl = Table(intel_rows, colWidths=[42 * mm, 136 * mm], repeatRows=1)
    intel_tbl.setStyle(TableStyle([
        ("BACKGROUND", (0, 0), (-1, 0), ESPRESSO),
        ("ROWBACKGROUNDS", (0, 1), (-1, -1), [WHITE, CREAM]),
        ("VALIGN", (0, 0), (-1, -1), "TOP"),
        ("GRID", (0, 0), (-1, -1), 0.45, BORDER),
        ("TOPPADDING", (0, 0), (-1, -1), 6),
        ("BOTTOMPADDING", (0, 0), (-1, -1), 6),
        ("LEFTPADDING", (0, 0), (-1, -1), 8),
        ("RIGHTPADDING", (0, 0), (-1, -1), 8),
    ]))
    story.append(intel_tbl)
    story.append(Spacer(1, 10))

    # Official Sign-off Block
    prepared_by = admin_user.get("name", "Orderyar System") if admin_user else "Orderyar System"
    sign_tbl = Table(
        [[
            Paragraph(
                f"<b>Prepared By</b><br/><br/>______________________________<br/>"
                f"<font size='7.3' color='#6E6259'>{xml_escape(prepared_by)} · Orderyar Analytics</font>",
                s_body,
            ),
            Paragraph(
                "<b>Reviewed &amp; Approved By</b><br/><br/>______________________________<br/>"
                "<font size='7.3' color='#6E6259'>Restaurant Manager / Owner</font>",
                s_body,
            ),
        ]],
        colWidths=[89 * mm, 89 * mm],
    )
    sign_tbl.setStyle(TableStyle([
        ("BACKGROUND", (0, 0), (-1, -1), CREAM), ("BOX", (0, 0), (-1, -1), 0.6, BORDER),
        ("LEFTPADDING", (0, 0), (-1, -1), 12), ("RIGHTPADDING", (0, 0), (-1, -1), 12),
        ("TOPPADDING", (0, 0), (-1, -1), 7), ("BOTTOMPADDING", (0, 0), (-1, -1), 7),
    ]))
    story.append(sign_tbl)

    doc.build(story, canvasmaker=_make_numbered_canvas(ref_id, data["restaurant_name"], generated_str))
    return buf.getvalue(), filename
