"""Automated FastAPI unit and API contract tests (zero live AWS/RDS dependency)."""

from __future__ import annotations

from datetime import datetime, timezone
from typing import Any, Optional

import pytest
from fastapi.testclient import TestClient

from app.main import app, get_repository
from app.schemas import ItemCreate, ItemUpdate


class InMemoryRepository:
    """Deterministic in-memory repository stub for CI unit testing."""

    def __init__(self, healthy: bool = True) -> None:
        self.healthy = healthy
        self._items: dict[int, dict[str, Any]] = {}
        self._seq = 1

    def check_health(self) -> dict[str, Any]:
        if not self.healthy:
            raise RuntimeError("Simulated RDS outage")
        return {"database": "cloudtrack", "ssl_in_use": True, "server_version": "16.4 (stub)"}

    def list_items(
        self,
        status: Optional[str] = None,
        category: Optional[str] = None,
        search: Optional[str] = None,
    ) -> list[dict[str, Any]]:
        rows = list(self._items.values())
        if status:
            rows = [r for r in rows if r["status"] == status]
        if category:
            rows = [r for r in rows if r["category"] == category]
        if search:
            q = search.lower()
            rows = [r for r in rows if q in r["title"].lower() or q in r["owner"].lower() or q in r["notes"].lower()]
        return sorted(rows, key=lambda r: r["id"], reverse=True)

    def get_item(self, item_id: int) -> Optional[dict[str, Any]]:
        return self._items.get(item_id)

    def create_item(self, payload: ItemCreate) -> dict[str, Any]:
        now = datetime.now(timezone.utc)
        row = {
            "id": self._seq,
            "title": payload.title.strip(),
            "category": payload.category,
            "owner": payload.owner.strip(),
            "status": payload.status,
            "priority": payload.priority,
            "notes": payload.notes.strip(),
            "created_at": now,
            "updated_at": now,
        }
        self._items[self._seq] = row
        self._seq += 1
        return row

    def update_item(self, item_id: int, payload: ItemUpdate) -> Optional[dict[str, Any]]:
        row = self._items.get(item_id)
        if not row:
            return None
        for k, v in payload.model_dump(exclude_unset=True).items():
            if v is not None:
                row[k] = v.strip() if isinstance(v, str) else v
        row["updated_at"] = datetime.now(timezone.utc)
        return row

    def delete_item(self, item_id: int) -> bool:
        return self._items.pop(item_id, None) is not None

    def get_summary(self) -> dict[str, int]:
        rows = list(self._items.values())
        return {
            "total": len(rows),
            "open": sum(1 for r in rows if r["status"] == "Open"),
            "in_progress": sum(1 for r in rows if r["status"] == "In Progress"),
            "resolved": sum(1 for r in rows if r["status"] == "Resolved"),
            "critical_open": sum(1 for r in rows if r["priority"] == "Critical" and r["status"] != "Resolved"),
        }


@pytest.fixture()
def client() -> TestClient:
    repo = InMemoryRepository(healthy=True)
    app.dependency_overrides[get_repository] = lambda: repo
    with TestClient(app) as test_client:
        yield test_client
    app.dependency_overrides.clear()


def test_liveness_health_endpoint(client: TestClient) -> None:
    resp = client.get("/api/health")
    assert resp.status_code == 200
    body = resp.json()
    assert body["status"] == "healthy"
    assert body["service"] == "cloudtrack-api"


def test_database_readiness_connected(client: TestClient) -> None:
    resp = client.get("/api/health/db")
    assert resp.status_code == 200
    body = resp.json()
    assert body["status"] == "connected"
    assert body["ssl_in_use"] is True


def test_database_readiness_returns_503_on_outage() -> None:
    repo = InMemoryRepository(healthy=False)
    app.dependency_overrides[get_repository] = lambda: repo
    with TestClient(app) as failing_client:
        resp = failing_client.get("/api/health/db")
        assert resp.status_code == 503
    app.dependency_overrides.clear()


def test_full_crud_and_summary_lifecycle(client: TestClient) -> None:
    # Create
    create_resp = client.post(
        "/api/items",
        json={
            "title": "Enable RDS Multi-AZ in prod",
            "category": "Database",
            "owner": "platform-team",
            "status": "Open",
            "priority": "Critical",
            "notes": "Verify synchronous standby failover.",
        },
    )
    assert create_resp.status_code == 201
    created = create_resp.json()
    item_id = created["id"]
    assert created["title"] == "Enable RDS Multi-AZ in prod"

    # List & Filter
    list_resp = client.get("/api/items?category=Database&search=Multi-AZ")
    assert list_resp.status_code == 200
    assert len(list_resp.json()) == 1

    # Summary KPIs
    summary_resp = client.get("/api/summary")
    assert summary_resp.status_code == 200
    assert summary_resp.json()["critical_open"] == 1

    # Patch status -> Resolved
    patch_resp = client.patch(f"/api/items/{item_id}", json={"status": "Resolved"})
    assert patch_resp.status_code == 200
    assert patch_resp.json()["status"] == "Resolved"
    assert client.get("/api/summary").json()["critical_open"] == 0

    # Delete & Verify 404
    del_resp = client.delete(f"/api/items/{item_id}")
    assert del_resp.status_code == 204
    assert client.get(f"/api/items/{item_id}").status_code == 404


def test_validation_rejects_invalid_payload(client: TestClient) -> None:
    resp = client.post(
        "/api/items",
        json={"title": "No", "category": "InvalidCategory", "owner": "x"},
    )
    assert resp.status_code == 422
