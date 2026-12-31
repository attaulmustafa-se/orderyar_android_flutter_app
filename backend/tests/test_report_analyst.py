"""Automated tests for expanded 3-page PDF reports, report history, issues, locations & AI Analyst chat."""


def test_expanded_report_history_and_analyst_chat(client, admin_headers, customer_headers):
    # Generate a PDF report (also persists summary into report_history)
    pdf_res = client.get("/api/v1/reports/export/pdf?period=monthly&include_ai=true", headers=admin_headers)
    assert pdf_res.status_code == 200
    assert pdf_res.headers["content-type"] == "application/pdf"
    assert pdf_res.content.startswith(b"%PDF")

    # Report history contains the generated snapshot
    hist = client.get("/api/v1/reports/history", headers=admin_headers)
    assert hist.status_code == 200
    assert len(hist.json()) >= 1
    assert hist.json()[0]["ref_id"].startswith("OY-RPT-")

    # Customer cannot access report history or analyst chat
    assert client.get("/api/v1/reports/history", headers=customer_headers).status_code == 403
    assert client.post(
        "/api/v1/reports/analyst-chat",
        json={"question": "Show me sales", "period": "monthly"},
        headers=customer_headers,
    ).status_code == 403

    # Admin chats with the AI Report Analyst referencing live data & earlier history
    chat = client.post(
        "/api/v1/reports/analyst-chat",
        json={
            "question": "Predict tomorrow sales, list customer issues, and compare with previous reports.",
            "period": "monthly",
            "session_id": "test-analyst-1",
        },
        headers=admin_headers,
    )
    assert chat.status_code == 200
    body = chat.json()
    assert len(body["reply"]) > 20
    assert body["history_count"] >= 1
    assert len(body["messages"]) == 2
