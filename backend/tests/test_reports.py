"""Tests for Sales Reports REST APIs (/api/v1/reports)."""


def test_reports_require_admin_role(client, customer_headers) -> None:
    endpoints = [
        "/api/v1/reports/daily-sales",
        "/api/v1/reports/monthly-sales",
        "/api/v1/reports/total-orders",
        "/api/v1/reports/best-selling-items",
    ]
    for path in endpoints:
        assert client.get(path).status_code == 401
        assert client.get(path, headers=customer_headers).status_code == 403


def test_reports_return_live_mongodb_aggregations(client, admin_headers) -> None:
    daily = client.get("/api/v1/reports/daily-sales", params={"days": 7}, headers=admin_headers)
    assert daily.status_code == 200
    assert daily.json()["granularity"] == "daily"
    assert daily.json()["total_orders"] >= 3
    assert daily.json()["total_revenue"] > 0

    monthly = client.get("/api/v1/reports/monthly-sales", params={"months": 6}, headers=admin_headers)
    assert monthly.status_code == 200
    assert monthly.json()["granularity"] == "monthly"
    assert monthly.json()["total_orders"] >= 3

    totals = client.get("/api/v1/reports/total-orders", headers=admin_headers)
    assert totals.status_code == 200
    body = totals.json()
    assert body["total_orders"] >= 3
    assert set(body["status_breakdown"].keys()) == {
        "Pending",
        "Preparing",
        "Ready",
        "Completed",
        "Cancelled",
    }
    assert body["average_order_value"] > 0

    best = client.get("/api/v1/reports/best-selling-items", params={"limit": 3}, headers=admin_headers)
    assert best.status_code == 200
    top_items = best.json()
    assert 1 <= len(top_items) <= 3
    # Sorted descending by quantity_sold
    quantities = [item["quantity_sold"] for item in top_items]
    assert quantities == sorted(quantities, reverse=True)
