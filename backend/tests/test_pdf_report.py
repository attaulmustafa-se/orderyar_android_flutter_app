"""Automated tests for official PDF sales report generation with vector charts."""

import pytest


def test_pdf_report_requires_admin(client, customer_headers):
    assert client.get("/api/v1/reports/export/pdf?period=monthly").status_code == 401
    assert (
        client.get("/api/v1/reports/export/pdf?period=monthly", headers=customer_headers).status_code
        == 403
    )


@pytest.mark.parametrize("period", ["weekly", "monthly", "bimonthly", "yearly"])
def test_pdf_report_generates_valid_official_pdf_for_all_periods(client, admin_headers, period):
    res = client.get(f"/api/v1/reports/export/pdf?period={period}", headers=admin_headers)
    assert res.status_code == 200
    assert res.headers["content-type"].startswith("application/pdf")
    assert f"orderyar-sales-report-{period}-" in res.headers.get("content-disposition", "")
    assert res.content.startswith(b"%PDF-")
    assert len(res.content) > 4000


def test_pdf_report_rejects_invalid_period(client, admin_headers):
    res = client.get("/api/v1/reports/export/pdf?period=century", headers=admin_headers)
    assert res.status_code == 422
