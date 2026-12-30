"""Official executive PDF sales report generator with true vector charts.

Uses pure-Python ReportLab (`platypus` + `reportlab.graphics`) so Railway Docker
images stay lightweight while producing crisp infinite-resolution vector charts.
"""

from __future__ import annotations

from datetime import datetime, timedelta, timezone
import io
import json
import secrets
from typing import Any
from xml.sax.saxutils import escape as xml_escape

from pymongo.database import Database
from reportlab.graphics.charts.barcharts import VerticalBarChart
from reportlab.graphics.charts.legends import Legend
from reportlab.graphics.charts.piecharts import Pie
from reportlab.graphics.shapes import Drawing, Rect, String
from reportlab.lib import colors
from reportlab.lib.enums import TA_CENTER, TA_LEFT, TA_RIGHT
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

# Orderyar brand palette
ESPRESSO = colors.HexColor("#1B1714")
TERRACOTTA = colors.HexColor("#C84B28")
SAFFRON = colors.HexColor("#E89B3C")
FOREST = colors.HexColor("#235D3F")
SLATE_BLUE = colors.HexColor("#355C7D")
CRIMSON = colors.HexColor("#B42318")
CREAM = colors.HexColor("#FAF7F2")
BORDER = colors.HexColor("#E6DFD5")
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


def _fmt_pkr(value: float) -> str:
    return f"Rs. {value:,.0f}"


def _short_pkr(value: float) -> str:
    if value >= 1_000_000:
        return f"{value / 1_000_000:.1f}M"
    if value >= 1_000:
        return f"{value / 1_000:.1f}k"
    return f"{value:.0f}"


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
            self.line(16 * mm, 14 * mm, width - 16 * mm, 14 * mm)
            self.setFont("Helvetica", 7.5)
            self.setFillColor(MUTED)
            self.drawString(
                16 * mm,
                9.5 * mm,
                f"{restaurant_name} · Official Sales Report · Ref: {ref_id} · Generated {generated_pkt} PKT",
            )
            self.drawRightString(
                width - 16 * mm,
                9.5 * mm,
                f"Page {self._pageNumber} of {page_count}",
            )
            self.restoreState()

    return _NumberedCanvas


def _collect_period_analytics(period: str, db: Database) -> dict[str, Any]:
    cfg = PERIOD_CONFIG[period]
    now_utc = datetime.now(timezone.utc)
    since = (now_utc - timedelta(days=cfg["days"] - 1)).replace(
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

    # Source breakdown (non-cancelled revenue & count)
    source_stats: dict[str, dict[str, Any]] = {
        k: {"label": v, "count": 0, "revenue": 0.0} for k, v in SOURCE_LABELS.items()
    }
    for o in non_cancelled:
        src = str(o.get("source") or "cart")
        if src not in source_stats:
            src = "cart"
        source_stats[src]["count"] += 1
        source_stats[src]["revenue"] += float(o.get("total", 0.0))

    # Bucketed revenue series
    buckets: dict[str, dict[str, Any]] = {}
    for o in non_cancelled:
        dt = o.get("created_at")
        if not isinstance(dt, datetime):
            continue
        if dt.tzinfo is None:
            dt = dt.replace(tzinfo=timezone.utc)
        dt_pkt = dt.astimezone(PKT)
        if cfg["bucket"] == "day":
            key = dt_pkt.strftime("%Y-%m-%d")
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

    sub = subscription_repo.get_subscription(DEFAULT_RESTAURANT_KEY, db=db)
    restaurant_name = sub["restaurant_name"] if sub else DEFAULT_RESTAURANT_NAME

    return {
        "period": period,
        "period_label": cfg["label"],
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
        "series": series,
        "top_dishes": top_dishes,
    }


def _build_revenue_chart(series: list[dict[str, Any]], width: float = 505, height: float = 175) -> Drawing:
    drawing = Drawing(width, height)
    drawing.add(Rect(0, 0, width, height, fillColor=CREAM, strokeColor=BORDER, strokeWidth=0.6, rx=6, ry=6))
    drawing.add(String(14, height - 16, "Revenue Trend (PKR)", fontName="Helvetica-Bold", fontSize=10, fillColor=DARK_TEXT))

    if not series:
        drawing.add(
            String(
                width / 2,
                height / 2 - 5,
                "No non-cancelled orders recorded in this period.",
                fontName="Helvetica-Oblique",
                fontSize=9,
                fillColor=MUTED,
                textAnchor="middle",
            )
        )
        return drawing

    # Keep chart readable by showing up to 14 most recent buckets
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
    drawing.add(Rect(0, 0, width, height, fillColor=CREAM, strokeColor=BORDER, strokeWidth=0.6, rx=6, ry=6))
    drawing.add(String(12, height - 16, "Orders by Channel", fontName="Helvetica-Bold", fontSize=9.5, fillColor=DARK_TEXT))

    active = [v for v in source_stats.values() if v["count"] > 0]
    if not active:
        drawing.add(
            String(width / 2, height / 2 - 4, "No orders yet.", fontName="Helvetica-Oblique", fontSize=8.5, fillColor=MUTED, textAnchor="middle")
        )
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
        (
            palette[idx % len(palette)],
            f"{v['label']}: {v['count']} ({(v['count'] / total) * 100:.0f}%)",
        )
        for idx, v in enumerate(active)
    ]
    drawing.add(legend)
    return drawing


def _build_status_bar_chart(status_counts: dict[str, int], width: float = 246, height: float = 165) -> Drawing:
    drawing = Drawing(width, height)
    drawing.add(Rect(0, 0, width, height, fillColor=CREAM, strokeColor=BORDER, strokeWidth=0.6, rx=6, ry=6))
    drawing.add(String(12, height - 16, "Order Status Distribution", fontName="Helvetica-Bold", fontSize=9.5, fillColor=DARK_TEXT))

    statuses = [s.value for s in OrderStatus]
    values = [int(status_counts.get(st, 0)) for st in statuses]
    max_val = max(values) if values else 1
    if max_val == 0:
        drawing.add(
            String(width / 2, height / 2 - 4, "No orders yet.", fontName="Helvetica-Oblique", fontSize=8.5, fillColor=MUTED, textAnchor="middle")
        )
        return drawing

    chart = VerticalBarChart()
    chart.x = 30
    chart.y = 32
    chart.width = width - 46
    chart.height = height - 62
    chart.data = [values]
    chart.bars[0].fillColor = ESPRESSO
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


def _build_insights(data: dict[str, Any]) -> list[str]:
    insights: list[str] = []
    if data["series"]:
        peak = max(data["series"], key=lambda s: s["revenue"])
        insights.append(
            f"Peak revenue period was <b>{peak['label']}</b> generating <b>{_fmt_pkr(peak['revenue'])}</b> across {peak['orders']} order(s)."
        )
    if data["top_dishes"]:
        top = data["top_dishes"][0]
        insights.append(
            f"Best-selling dish was <b>{top['name']}</b> with <b>{top['qty']} unit(s)</b> sold ({_fmt_pkr(top['revenue'])})."
        )
    ai = data["source_stats"].get("ai_agent", {})
    if data["total_orders"] > 0 and ai.get("count", 0) > 0:
        share = (ai["count"] / data["total_orders"]) * 100.0
        insights.append(
            f"The Gemini AI ordering assistant drove <b>{ai['count']} order(s) ({share:.0f}%)</b> worth <b>{_fmt_pkr(ai['revenue'])}</b>."
        )
    insights.append(
        f"Overall order completion rate is <b>{data['fulfillment_rate']:.1f}%</b> with a cancellation rate of <b>{data['cancellation_rate']:.1f}%</b>."
    )
    return insights


def _generate_ai_narrative(data: dict[str, Any]) -> dict[str, Any] | None:
    """Request concise executive commentary from Gemini using ONLY verified DB metrics.

    Returns `None` gracefully when `GEMINI_API_KEY` is unset, quota fails, or JSON is invalid.
    """
    if not settings.gemini_api_key or not settings.gemini_api_key.strip():
        return None
    try:
        from google.genai import types

        from app.agent.gemini_client import get_gemini_client

        peak = max(data["series"], key=lambda s: s["revenue"]) if data["series"] else None
        facts = {
            "restaurant_name": data["restaurant_name"],
            "period_label": data["period_label"],
            "currency": settings.default_currency,
            "total_revenue_pkr": data["total_revenue"],
            "active_and_completed_orders": data["total_orders"],
            "cancelled_orders": data["cancelled_count"],
            "average_order_value_pkr": data["avg_order_value"],
            "fulfillment_rate_percent": data["fulfillment_rate"],
            "cancellation_rate_percent": data["cancellation_rate"],
            "peak_period": (
                {"label": peak["label"], "orders": peak["orders"], "revenue_pkr": peak["revenue"]}
                if peak
                else None
            ),
            "top_5_dishes": [
                {"name": d["name"], "qty_sold": d["qty"], "revenue_pkr": round(d["revenue"], 2)}
                for d in data["top_dishes"][:5]
            ],
            "channels": [
                {"channel": v["label"], "orders": v["count"], "revenue_pkr": round(v["revenue"], 2)}
                for v in data["source_stats"].values()
            ],
            "status_counts": data["status_counts"],
        }
        prompt = (
            "You are a senior restaurant business analyst writing an executive summary for an official sales PDF.\n"
            "STRICT RULES:\n"
            "1. Use ONLY the exact numbers, dish names, and percentages present in the JSON facts below.\n"
            "2. NEVER invent prices, percentages, dates, dishes, or comparisons not supported by the JSON.\n"
            "3. Keep every sentence concise, sharp, and executive-ready.\n"
            "4. Return STRICT JSON with exactly these keys:\n"
            '   - "executive_summary": string (1-2 sentences)\n'
            '   - "recommendations": array of 2 or 3 short actionable strings\n'
            '   - "watch_item": string (1 concise sentence highlighting a risk or opportunity)\n\n'
            f"VERIFIED_MONGODB_FACTS:\n{json.dumps(facts, ensure_ascii=True)}"
        )
        client = get_gemini_client()
        response = client.models.generate_content(
            model=settings.gemini_model,
            contents=prompt,
            config=types.GenerateContentConfig(
                response_mime_type="application/json",
                temperature=0.2,
                max_output_tokens=420,
            ),
        )
        raw_text = (response.text or "").strip()
        if not raw_text:
            return None
        parsed = json.loads(raw_text)
        summary = str(parsed.get("executive_summary") or "").strip()
        recs = [str(r).strip() for r in (parsed.get("recommendations") or []) if str(r).strip()][:3]
        watch = str(parsed.get("watch_item") or "").strip()
        if not summary:
            return None
        return {
            "executive_summary": summary,
            "recommendations": recs,
            "watch_item": watch,
        }
    except Exception:
        return None


def generate_sales_report_pdf(
    *,
    period: str = "monthly",
    include_ai: bool = True,
    admin_user: dict[str, Any] | None = None,
    db: Database | None = None,
) -> tuple[bytes, str]:
    """Generate an official branded PDF sales report and return `(pdf_bytes, filename)`."""
    norm = period.strip().lower()
    if norm not in PERIOD_CONFIG:
        norm = "monthly"

    target_db = db if db is not None else get_database()
    data = _collect_period_analytics(norm, target_db)
    now_pkt = datetime.now(PKT)
    ref_id = f"OY-RPT-{now_pkt.strftime('%Y%m%d')}-{secrets.token_hex(2).upper()}"
    generated_str = now_pkt.strftime("%b %d, %Y %I:%M %p")
    filename = f"orderyar-sales-report-{norm}-{now_pkt.strftime('%Y-%m-%d')}.pdf"

    buf = io.BytesIO()
    doc = SimpleDocTemplate(
        buf,
        pagesize=A4,
        leftMargin=16 * mm,
        rightMargin=16 * mm,
        topMargin=14 * mm,
        bottomMargin=20 * mm,
        title=f"Orderyar Sales Report ({data['period_label']})",
        author="Orderyar AI Restaurant Management",
    )

    styles = getSampleStyleSheet()
    s_section = ParagraphStyle("Section", parent=styles["Heading2"], fontName="Helvetica-Bold", fontSize=10.5, textColor=ESPRESSO, spaceBefore=6, spaceAfter=4)
    s_body = ParagraphStyle("Body", parent=styles["Normal"], fontName="Helvetica", fontSize=8.5, textColor=DARK_TEXT, leading=12.5)
    s_small = ParagraphStyle("Small", parent=styles["Normal"], fontName="Helvetica", fontSize=7.5, textColor=MUTED, leading=10)
    s_kpi_label = ParagraphStyle("KpiLabel", parent=styles["Normal"], fontName="Helvetica-Bold", fontSize=7, textColor=MUTED, alignment=TA_LEFT)
    s_kpi_val = ParagraphStyle("KpiVal", parent=styles["Normal"], fontName="Helvetica-Bold", fontSize=14, textColor=ESPRESSO, leading=17, spaceBefore=2)
    s_kpi_sub = ParagraphStyle("KpiSub", parent=styles["Normal"], fontName="Helvetica", fontSize=7, textColor=MUTED, spaceBefore=2)

    story: list[Any] = []

    # 1. Official Branded Header Banner
    header_html_left = Paragraph(
        f"<font color='#F4A261' size='8'><b>ORDERYAR · OFFICIAL FINANCIAL STATEMENT</b></font><br/>"
        f"<font color='#FFFFFF' size='17'><b>{data['restaurant_name']}</b></font><br/>"
        f"<font color='#CFC6BC' size='9'>Executive Sales &amp; Performance Report — {data['period_label']}</font>",
        ParagraphStyle("HdrL", leading=18, textColor=WHITE),
    )
    header_html_right = Paragraph(
        f"<font color='#CFC6BC' size='7.5'><b>REF:</b> {ref_id}<br/>"
        f"<b>PERIOD:</b> {data['since'].strftime('%b %d, %Y')} – {data['until'].strftime('%b %d, %Y')}<br/>"
        f"<b>GENERATED:</b> {generated_str} PKT<br/>"
        f"<b>CURRENCY:</b> {settings.default_currency}</font>",
        ParagraphStyle("HdrR", leading=11, alignment=TA_RIGHT, textColor=WHITE),
    )
    header_tbl = Table([[header_html_left, header_html_right]], colWidths=[116 * mm, 62 * mm])
    header_tbl.setStyle(
        TableStyle(
            [
                ("BACKGROUND", (0, 0), (-1, -1), ESPRESSO),
                ("VALIGN", (0, 0), (-1, -1), "MIDDLE"),
                ("LEFTPADDING", (0, 0), (-1, -1), 14),
                ("RIGHTPADDING", (0, 0), (-1, -1), 14),
                ("TOPPADDING", (0, 0), (-1, -1), 13),
                ("BOTTOMPADDING", (0, 0), (-1, -1), 13),
                ("LINEBELOW", (0, 0), (-1, -1), 3, TERRACOTTA),
            ]
        )
    )
    story.append(header_tbl)
    story.append(Spacer(1, 10))

    # 2. 4-Card KPI Strip
    kpis = [
        ("TOTAL REVENUE", _fmt_pkr(data["total_revenue"]), "Excludes cancelled orders"),
        ("ACTIVE / COMPLETED ORDERS", str(data["total_orders"]), f"{data['cancelled_count']} cancelled"),
        ("AVG. ORDER VALUE", _fmt_pkr(data["avg_order_value"]), "Net revenue per order"),
        ("FULFILLMENT RATE", f"{data['fulfillment_rate']:.1f}%", f"{data['completed_count']} completed"),
    ]
    kpi_cells = [
        [Paragraph(lbl, s_kpi_label), Paragraph(val, s_kpi_val), Paragraph(sub, s_kpi_sub)]
        for lbl, val, sub in kpis
    ]
    kpi_tbl = Table([kpi_cells], colWidths=[44.5 * mm] * 4, spaceBefore=0, spaceAfter=4)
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
                ("LINEABOVE", (2, 0), (2, 0), 2.5, SAFFRON),
                ("LINEABOVE", (3, 0), (3, 0), 2.5, FOREST),
                ("LEFTPADDING", (0, 0), (-1, -1), 9),
                ("RIGHTPADDING", (0, 0), (-1, -1), 7),
                ("TOPPADDING", (0, 0), (-1, -1), 8),
                ("BOTTOMPADDING", (0, 0), (-1, -1), 8),
                ("VALIGN", (0, 0), (-1, -1), "TOP"),
            ]
        )
    )
    story.append(kpi_tbl)
    story.append(Spacer(1, 8))

    # 3. Vector Revenue Trend Chart
    story.append(Paragraph("Revenue Performance Trend", s_section))
    story.append(_build_revenue_chart(data["series"], width=178 * mm, height=62 * mm))
    story.append(Spacer(1, 8))

    # 4. Side-by-side Pie & Status Distribution Vector Charts
    story.append(Paragraph("Channel & Fulfillment Breakdown", s_section))
    charts_row = Table(
        [
            [
                _build_source_pie_chart(data["source_stats"], width=87 * mm, height=58 * mm),
                _build_status_bar_chart(data["status_counts"], width=87 * mm, height=58 * mm),
            ]
        ],
        colWidths=[89 * mm, 89 * mm],
    )
    charts_row.setStyle(
        TableStyle(
            [
                ("VALIGN", (0, 0), (-1, -1), "TOP"),
                ("LEFTPADDING", (0, 0), (-1, -1), 0),
                ("RIGHTPADDING", (0, 0), (-1, -1), 0),
                ("TOPPADDING", (0, 0), (-1, -1), 0),
                ("BOTTOMPADDING", (0, 0), (-1, -1), 0),
            ]
        )
    )
    story.append(charts_row)
    story.append(Spacer(1, 9))

    # 5. Executive Highlights Box (Gemini AI Narrative with Deterministic Fallback)
    ai_narrative = _generate_ai_narrative(data) if include_ai else None
    if ai_narrative is not None:
        rec_html = "".join(
            f"<br/>•  {xml_escape(rec)}" for rec in ai_narrative["recommendations"]
        )
        watch_html = (
            f"<br/><b>Watch Item:</b> {xml_escape(ai_narrative['watch_item'])}"
            if ai_narrative.get("watch_item")
            else ""
        )
        box_title = "GEMINI AI EXECUTIVE ANALYSIS"
        box_content = (
            f"<font size='8' color='#1F1A17'>{xml_escape(ai_narrative['executive_summary'])}"
            f"{rec_html}{watch_html}</font>"
            "<br/><font size='6.8' color='#6E6259'><i>AI commentary grounded strictly on verified MongoDB metrics above.</i></font>"
        )
        box_bg = colors.HexColor("#F4F0FA")
        box_accent = colors.HexColor("#5B3E96")
    else:
        insights_html = "<br/>".join(f"•  {line}" for line in _build_insights(data))
        box_title = "EXECUTIVE HIGHLIGHTS"
        box_content = f"<font size='8.2' color='#1F1A17'>{insights_html}</font>"
        box_bg = colors.HexColor("#FCECE7")
        box_accent = TERRACOTTA

    insights_tbl = Table(
        [
            [
                Paragraph(
                    f"<b>{box_title}</b><br/>{box_content}",
                    ParagraphStyle("Ins", fontName="Helvetica", fontSize=8.2, textColor=box_accent, leading=12.5),
                )
            ]
        ],
        colWidths=[178 * mm],
    )
    insights_tbl.setStyle(
        TableStyle(
            [
                ("BACKGROUND", (0, 0), (-1, -1), box_bg),
                ("LINEBEFORE", (0, 0), (0, -1), 3, box_accent),
                ("LEFTPADDING", (0, 0), (-1, -1), 11),
                ("RIGHTPADDING", (0, 0), (-1, -1), 11),
                ("TOPPADDING", (0, 0), (-1, -1), 7),
                ("BOTTOMPADDING", (0, 0), (-1, -1), 7),
            ]
        )
    )
    story.append(insights_tbl)

    # ---------------- Page 2: Detailed Financial Tables ----------------
    story.append(PageBreak())

    story.append(Paragraph("Detailed Sales Breakdown by Period", s_section))
    period_rows: list[list[Any]] = [["Period", "Orders", "Revenue (PKR)", "Share %"]]
    rev_base = data["total_revenue"] if data["total_revenue"] > 0 else 1.0
    if data["series"]:
        for entry in data["series"]:
            share = (entry["revenue"] / rev_base) * 100.0
            period_rows.append(
                [entry["label"], str(entry["orders"]), _fmt_pkr(entry["revenue"]), f"{share:.1f}%"]
            )
    else:
        period_rows.append(["No data recorded", "0", "Rs. 0", "0.0%"])
    period_rows.append(["TOTAL", str(data["total_orders"]), _fmt_pkr(data["total_revenue"]), "100.0%"])

    p_tbl = Table(period_rows, colWidths=[60 * mm, 32 * mm, 54 * mm, 32 * mm], repeatRows=1)
    p_tbl.setStyle(
        TableStyle(
            [
                ("BACKGROUND", (0, 0), (-1, 0), ESPRESSO),
                ("TEXTCOLOR", (0, 0), (-1, 0), WHITE),
                ("FONTNAME", (0, 0), (-1, 0), "Helvetica-Bold"),
                ("FONTSIZE", (0, 0), (-1, -1), 8.5),
                ("ROWBACKGROUNDS", (0, 1), (-1, -2), [WHITE, CREAM]),
                ("BACKGROUND", (0, -1), (-1, -1), colors.HexColor("#F3ECE1")),
                ("FONTNAME", (0, -1), (-1, -1), "Helvetica-Bold"),
                ("ALIGN", (1, 0), (-1, -1), "RIGHT"),
                ("GRID", (0, 0), (-1, -1), 0.4, BORDER),
                ("TOPPADDING", (0, 0), (-1, -1), 4),
                ("BOTTOMPADDING", (0, 0), (-1, -1), 4),
                ("LEFTPADDING", (0, 0), (-1, -1), 8),
                ("RIGHTPADDING", (0, 0), (-1, -1), 8),
            ]
        )
    )
    story.append(p_tbl)
    story.append(Spacer(1, 6))

    # Top-selling dishes table
    story.append(Paragraph("Top 10 Best-Selling Dishes", s_section))
    dish_rows: list[list[Any]] = [["#", "Dish Name", "Qty Sold", "Revenue (PKR)", "Share %"]]
    if data["top_dishes"]:
        for idx, d in enumerate(data["top_dishes"], start=1):
            share = (d["revenue"] / rev_base) * 100.0
            dish_rows.append(
                [str(idx), d["name"], str(d["qty"]), _fmt_pkr(d["revenue"]), f"{share:.1f}%"]
            )
    else:
        dish_rows.append(["—", "No items sold in this period", "0", "Rs. 0", "0.0%"])

    d_tbl = Table(dish_rows, colWidths=[14 * mm, 82 * mm, 24 * mm, 36 * mm, 22 * mm], repeatRows=1)
    d_tbl.setStyle(
        TableStyle(
            [
                ("BACKGROUND", (0, 0), (-1, 0), TERRACOTTA),
                ("TEXTCOLOR", (0, 0), (-1, 0), WHITE),
                ("FONTNAME", (0, 0), (-1, 0), "Helvetica-Bold"),
                ("FONTSIZE", (0, 0), (-1, -1), 8.5),
                ("ROWBACKGROUNDS", (0, 1), (-1, -1), [WHITE, CREAM]),
                ("ALIGN", (0, 0), (0, -1), "CENTER"),
                ("ALIGN", (2, 0), (-1, -1), "RIGHT"),
                ("GRID", (0, 0), (-1, -1), 0.4, BORDER),
                ("TOPPADDING", (0, 0), (-1, -1), 3.8),
                ("BOTTOMPADDING", (0, 0), (-1, -1), 3.8),
                ("LEFTPADDING", (0, 0), (-1, -1), 7),
                ("RIGHTPADDING", (0, 0), (-1, -1), 7),
            ]
        )
    )
    story.append(d_tbl)
    story.append(Spacer(1, 6))

    # Channel Summary Table
    story.append(Paragraph("Order Channel Performance", s_section))
    ch_rows: list[list[Any]] = [["Channel", "Orders", "Revenue (PKR)", "Order Share %"]]
    tot_ord = data["total_orders"] if data["total_orders"] > 0 else 1
    for st in data["source_stats"].values():
        ch_rows.append(
            [
                st["label"],
                str(st["count"]),
                _fmt_pkr(st["revenue"]),
                f"{(st['count'] / tot_ord) * 100.0:.1f}%" if data["total_orders"] > 0 else "0.0%",
            ]
        )
    c_tbl = Table(ch_rows, colWidths=[60 * mm, 32 * mm, 54 * mm, 32 * mm], repeatRows=1)
    c_tbl.setStyle(
        TableStyle(
            [
                ("BACKGROUND", (0, 0), (-1, 0), ESPRESSO),
                ("TEXTCOLOR", (0, 0), (-1, 0), WHITE),
                ("FONTNAME", (0, 0), (-1, 0), "Helvetica-Bold"),
                ("FONTSIZE", (0, 0), (-1, -1), 8.5),
                ("ROWBACKGROUNDS", (0, 1), (-1, -1), [WHITE, CREAM]),
                ("ALIGN", (1, 0), (-1, -1), "RIGHT"),
                ("GRID", (0, 0), (-1, -1), 0.4, BORDER),
                ("TOPPADDING", (0, 0), (-1, -1), 4),
                ("BOTTOMPADDING", (0, 0), (-1, -1), 4),
                ("LEFTPADDING", (0, 0), (-1, -1), 8),
                ("RIGHTPADDING", (0, 0), (-1, -1), 8),
            ]
        )
    )
    story.append(c_tbl)
    story.append(Spacer(1, 10))

    # Official Sign-off Block
    prepared_by = admin_user.get("name", "Orderyar System") if admin_user else "Orderyar System"
    sign_tbl = Table(
        [
            [
                Paragraph(
                    f"<b>Prepared By</b><br/><br/>______________________________<br/>"
                    f"<font size='7.5' color='#6E6259'>{prepared_by} · Automated Reporting</font>",
                    s_body,
                ),
                Paragraph(
                    "<b>Reviewed &amp; Approved By</b><br/><br/>______________________________<br/>"
                    "<font size='7.5' color='#6E6259'>Restaurant Manager / Owner</font>",
                    s_body,
                ),
            ]
        ],
        colWidths=[89 * mm, 89 * mm],
    )
    sign_tbl.setStyle(
        TableStyle(
            [
                ("BACKGROUND", (0, 0), (-1, -1), CREAM),
                ("BOX", (0, 0), (-1, -1), 0.6, BORDER),
                ("LEFTPADDING", (0, 0), (-1, -1), 12),
                ("RIGHTPADDING", (0, 0), (-1, -1), 12),
                ("TOPPADDING", (0, 0), (-1, -1), 7),
                ("BOTTOMPADDING", (0, 0), (-1, -1), 7),
            ]
        )
    )
    story.append(sign_tbl)
    story.append(Spacer(1, 6))
    story.append(
        Paragraph(
            "<b>Data Integrity Note:</b> Figures are aggregated directly from live MongoDB Atlas order records. "
            "Cancelled orders are tracked in status distribution and excluded from revenue, order count, and average order value totals.",
            s_small,
        )
    )

    doc.build(story, canvasmaker=_make_numbered_canvas(ref_id, data["restaurant_name"], generated_str))

    audit_service.log_event(
        module="reports",
        action="reports.exported_pdf",
        summary=f"Generated official {norm} PDF sales report ({ref_id}){' with AI insights' if ai_narrative else ''}",
        actor=admin_user,
        entity_type="report",
        entity_id=ref_id,
        details={
            "period": norm,
            "include_ai": include_ai,
            "ai_generated": ai_narrative is not None,
            "total_orders": data["total_orders"],
            "total_revenue": data["total_revenue"],
        },
        db=target_db,
    )

    return buf.getvalue(), filename
