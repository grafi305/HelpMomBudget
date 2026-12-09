"""Unit tests for the save_month Lambda. They use a fake table, so no AWS is needed.

Run from backend/lambda/save_month:
    python -m pytest
"""

import json

import pytest

import app


class FakeTable:
    def __init__(self):
        self.items = []

    def put_item(self, Item):
        self.items.append(Item)


@pytest.fixture
def table(monkeypatch):
    fake = FakeTable()
    monkeypatch.setattr(app, "get_table", lambda: fake)
    monkeypatch.setenv("USER_ID", "mom")
    return fake


def make_event(month="2026-12", body=None):
    if body is None:
        body = {"month": month, "year": 2026, "monthNumber": 12, "totalCents": 48500}
    return {
        "pathParameters": {"month": month},
        "body": body if isinstance(body, str) else json.dumps(body),
    }


def test_saves_valid_month(table):
    response = app.handler(make_event(), None)

    assert response["statusCode"] == 200
    assert len(table.items) == 1
    saved = table.items[0]
    assert saved["userId"] == "mom"
    assert saved["month"] == "2026-12"
    assert saved["totalCents"] == 48500
    assert "updatedAt" in saved


def test_zero_total_is_allowed(table):
    response = app.handler(make_event(body={"month": "2026-12", "totalCents": 0}), None)

    assert response["statusCode"] == 200
    assert table.items[0]["totalCents"] == 0


@pytest.mark.parametrize("month", ["2026-13", "2026-00", "26-12", "2026-1", "", "../etc"])
def test_rejects_bad_month_in_url(table, month):
    response = app.handler(make_event(month=month, body={"totalCents": 100}), None)

    assert response["statusCode"] == 400
    assert table.items == []


@pytest.mark.parametrize("body", ["not json", "[1, 2]", ""])
def test_rejects_bad_body(table, body):
    response = app.handler(make_event(body=body), None)

    assert response["statusCode"] == 400
    assert table.items == []


@pytest.mark.parametrize("total", [-1, 12.5, "100", True, None, 10_000_000_001])
def test_rejects_bad_total(table, total):
    response = app.handler(make_event(body={"month": "2026-12", "totalCents": total}), None)

    assert response["statusCode"] == 400
    assert table.items == []


def test_rejects_month_mismatch(table):
    response = app.handler(make_event(month="2026-12", body={"month": "2026-11", "totalCents": 5}), None)

    assert response["statusCode"] == 400
    assert table.items == []
