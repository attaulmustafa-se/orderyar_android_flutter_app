"""Admin AI Report Analyst chat service — grounded on live period analytics
AND earlier saved report snapshots from MongoDB `report_history`."""

from __future__ import annotations

from datetime import datetime, timezone
import json
from typing import Any

from pymongo.database import Database

from app.core.config import settings
from app.services import pdf_report_service
from app.utils.constants import CollectionName


def _build_deterministic_reply(
    question: str,
    live: dict[str, Any],
    history: list[dict[str, Any]],
) -> str:
    q = question.lower()
    bf = live["baseline_forecast"]
    lines = [
        f"Based on live {live['period_label']} data: Revenue is Rs. {live['total_revenue']:,.0f} "
        f"across {live['total_orders']} non-cancelled order(s) (AOV Rs. {live['avg_order_value']:,.0f}, "
        f"fulfillment {live['fulfillment_rate']:.1f}%, cancellation {live['cancellation_rate']:.1f}%)."
    ]
    if any(k in q for k in ("predict", "forecast", "tomorrow", "next week", "demand", "portion")):
        lines.append(
            f"Projected tomorrow's sales: Rs. {bf['tomorrow_pkr']:,.0f} and next 7 days: Rs. {bf['next_7d_pkr']:,.0f}."
        )
        if live["demand_forecast"]:
            lines.append(
                "Estimated 7-day portions: "
                + ", ".join(f"{d['dish']} (~{d['next_7d_portions']})" for d in live["demand_forecast"][:4])
                + "."
            )
    if any(k in q for k in ("issue", "complaint", "feedback", "rating", "problem", "ai")):
        lines.append(
            f"Customer order issues (≤3★): {len(live['customer_issues'])}. "
            f"AI assistant unhelpful ratings: {live['ai_unhelpful_count']} of {live['ai_feedback_count']}."
        )
        if live["customer_issues"]:
            top_i = live["customer_issues"][0]
            lines.append(f"Most recent order issue: {top_i['order_number']} ({top_i['rating']}/5) — {top_i['comment']}")
    if any(k in q for k in ("location", "area", "zone", "where", "sector", "table")):
        if live["top_locations"]:
            lines.append(
                "Top order locations: "
                + ", ".join(f"{l['location']} ({l['orders']} orders)" for l in live["top_locations"][:4])
                + "."
            )
    if any(k in q for k in ("history", "previous", "earlier", "compare", "trend", "last")):
        if history:
            prev = history[0]
            lines.append(
                f"Latest saved report ({prev['ref_id']}, {prev['period_label']}): "
                f"Rs. {prev['total_revenue']:,.0f} across {prev['total_orders']} orders."
            )
        else:
            lines.append("No earlier reports saved yet — generate a PDF report to start building comparison history.")
    if len(lines) == 1:
        top_dish = live["top_dishes"][0]["name"] if live["top_dishes"] else "no top dish yet"
        lines.append(
            f"Top dish: {top_dish}. Forecast next 7 days: Rs. {bf['next_7d_pkr']:,.0f}. "
            f"Anomalies: {' '.join(live['anomalies'][:2])}"
        )
    return " ".join(lines)


def get_chat_messages(session_id: str, db: Database) -> list[dict[str, Any]]:
    doc = db[CollectionName.ADMIN_REPORT_CHATS.value].find_one({"session_id": session_id})
    return list((doc or {}).get("messages") or [])


def ask_report_analyst(
    *,
    question: str,
    period: str = "monthly",
    session_id: str = "default-admin-analyst",
    admin_user: dict[str, Any] | None = None,
    db: Database,
) -> dict[str, Any]:
    live = pdf_report_service.collect_period_analytics(period, db)
    history = pdf_report_service.list_report_history(limit=6, db=db)
    prior_messages = get_chat_messages(session_id, db)[-8:]

    reply = ""
    used_model = "deterministic"

    if settings.gemini_api_key and settings.gemini_api_key.strip():
        try:
            from google.genai import types
            from app.agent.gemini_client import get_gemini_client

            context = {
                "live_period_analytics": {
                    "period_label": live["period_label"],
                    "total_revenue_pkr": live["total_revenue"],
                    "non_cancelled_orders": live["total_orders"],
                    "cancelled_orders": live["cancelled_count"],
                    "cancellation_rate_percent": live["cancellation_rate"],
                    "fulfillment_rate_percent": live["fulfillment_rate"],
                    "average_order_value_pkr": live["avg_order_value"],
                    "peak_hour": live["peak_hour"],
                    "peak_day": live["peak_day"],
                    "repeat_rate_percent": live["repeat_rate"],
                    "order_type_counts": live["order_type_counts"],
                    "top_dishes": live["top_dishes"][:8],
                    "top_locations": live["top_locations"][:6],
                    "avg_order_rating": live["avg_order_rating"],
                    "customer_issues": live["customer_issues"][:6],
                    "cancellation_reasons": live["cancel_reasons"],
                    "ai_satisfaction_percent": live["ai_satisfaction"],
                    "ai_issues": live["ai_issues"][:6],
                    "baseline_forecast": live["baseline_forecast"],
                    "demand_forecast_next_7d": live["demand_forecast"],
                    "anomalies": live["anomalies"],
                },
                "earlier_report_history": history,
                "recent_chat": prior_messages[-4:],
            }
            prompt = (
                "You are Orderyar's senior restaurant analytics advisor chatting directly with the restaurant admin.\n"
                "Rules:\n"
                "- Base every claim, number, comparison, dish name, rating, and location ONLY on the JSON context below.\n"
                "- Compare live data against earlier_report_history when relevant.\n"
                "- Give direct, practical, concise operational advice in plain clean prose (no asterisks, no markdown headers, no emojis).\n\n"
                f"CONTEXT_JSON:\n{json.dumps(context, ensure_ascii=True)}\n\n"
                f"ADMIN_QUESTION: {question.strip()}"
            )
            client = get_gemini_client()
            resp = client.models.generate_content(
                model=settings.gemini_model,
                contents=prompt,
                config=types.GenerateContentConfig(temperature=0.25, max_output_tokens=600),
            )
            text = (resp.text or "").strip().replace("**", "").replace("*", "")
            if text:
                reply = text
                used_model = settings.gemini_model
        except Exception:
            reply = ""

    if not reply:
        reply = _build_deterministic_reply(question, live, history)

    now = datetime.now(timezone.utc)
    new_entries = [
        {"role": "admin", "text": question.strip(), "created_at": now.isoformat()},
        {"role": "analyst", "text": reply, "source": used_model, "created_at": now.isoformat()},
    ]
    db[CollectionName.ADMIN_REPORT_CHATS.value].update_one(
        {"session_id": session_id},
        {
            "$push": {"messages": {"$each": new_entries, "$slice": -40}},
            "$set": {
                "period": live["period"],
                "updated_at": now,
                "admin_name": admin_user.get("name", "Admin") if admin_user else "Admin",
            },
        },
        upsert=True,
    )
    return {
        "session_id": session_id,
        "period": live["period"],
        "reply": reply,
        "source": used_model,
        "history_count": len(history),
        "messages": get_chat_messages(session_id, db),
    }
