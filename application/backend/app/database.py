"""PostgreSQL persistence layer for CloudTrack (Amazon RDS + local Docker)."""

from __future__ import annotations

import logging
from contextlib import contextmanager
from typing import Any, Iterator, Optional

import psycopg
from psycopg.rows import dict_row

from app.config import Settings
from app.schemas import ItemCreate, ItemUpdate

logger = logging.getLogger("cloudtrack.database")

SCHEMA_SQL = """
CREATE TABLE IF NOT EXISTS service_items (
    id SERIAL PRIMARY KEY,
    title VARCHAR(120) NOT NULL,
    category VARCHAR(32) NOT NULL,
    owner VARCHAR(80) NOT NULL,
    status VARCHAR(32) NOT NULL DEFAULT 'Open',
    priority VARCHAR(32) NOT NULL DEFAULT 'Medium',
    notes TEXT NOT NULL DEFAULT '',
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
"""


class PostgresRepository:
    """Encapsulates all PostgreSQL queries with parameterized statements (SQL-injection safe)."""

    def __init__(self, settings: Settings) -> None:
        self.settings = settings

    @contextmanager
    def _connection(self) -> Iterator[psycopg.Connection[Any]]:
        cfg = self.settings.get_database_config()
        conn = psycopg.connect(
            host=cfg.host,
            port=cfg.port,
            dbname=cfg.dbname,
            user=cfg.user,
            password=cfg.password,
            sslmode=cfg.sslmode,
            connect_timeout=5,
            row_factory=dict_row,
        )
        try:
            yield conn
            conn.commit()
        except Exception:
            conn.rollback()
            raise
        finally:
            conn.close()

    def init_schema(self) -> None:
        with self._connection() as conn:
            with conn.cursor() as cur:
                cur.execute(SCHEMA_SQL)
        logger.info("Verified PostgreSQL schema for service_items.")

    def check_health(self) -> dict[str, Any]:
        with self._connection() as conn:
            with conn.cursor() as cur:
                cur.execute("SHOW server_version;")
                version_row = cur.fetchone()
                cur.execute(
                    """
                    SELECT ssl FROM pg_stat_ssl
                    WHERE pid = pg_backend_pid();
                    """
                )
                ssl_row = cur.fetchone()
                return {
                    "database": self.settings.db_name,
                    "server_version": version_row["server_version"] if version_row else "unknown",
                    "ssl_in_use": bool(ssl_row["ssl"]) if ssl_row else False,
                }

    def list_items(
        self,
        status: Optional[str] = None,
        category: Optional[str] = None,
        search: Optional[str] = None,
    ) -> list[dict[str, Any]]:
        clauses: list[str] = []
        params: list[Any] = []

        if status:
            clauses.append("status = %s")
            params.append(status)
        if category:
            clauses.append("category = %s")
            params.append(category)
        if search:
            clauses.append("(title ILIKE %s OR owner ILIKE %s OR notes ILIKE %s)")
            like = f"%{search}%"
            params.extend([like, like, like])

        where_sql = f"WHERE {' AND '.join(clauses)}" if clauses else ""
        query = f"""
            SELECT id, title, category, owner, status, priority, notes, created_at, updated_at
            FROM service_items
            {where_sql}
            ORDER BY id DESC;
        """
        with self._connection() as conn:
            with conn.cursor() as cur:
                cur.execute(query, params)
                return list(cur.fetchall())

    def get_item(self, item_id: int) -> Optional[dict[str, Any]]:
        with self._connection() as conn:
            with conn.cursor() as cur:
                cur.execute(
                    """
                    SELECT id, title, category, owner, status, priority, notes, created_at, updated_at
                    FROM service_items
                    WHERE id = %s;
                    """,
                    (item_id,),
                )
                return cur.fetchone()

    def create_item(self, payload: ItemCreate) -> dict[str, Any]:
        with self._connection() as conn:
            with conn.cursor() as cur:
                cur.execute(
                    """
                    INSERT INTO service_items (title, category, owner, status, priority, notes)
                    VALUES (%s, %s, %s, %s, %s, %s)
                    RETURNING id, title, category, owner, status, priority, notes, created_at, updated_at;
                    """,
                    (
                        payload.title.strip(),
                        payload.category,
                        payload.owner.strip(),
                        payload.status,
                        payload.priority,
                        payload.notes.strip(),
                    ),
                )
                row = cur.fetchone()
                assert row is not None
                return row

    def update_item(self, item_id: int, payload: ItemUpdate) -> Optional[dict[str, Any]]:
        updates = payload.model_dump(exclude_unset=True)
        if not updates:
            return self.get_item(item_id)

        allowed_fields = {"title", "category", "owner", "status", "priority", "notes"}
        set_parts: list[str] = []
        params: list[Any] = []
        for field, value in updates.items():
            if field in allowed_fields and value is not None:
                set_parts.append(f"{field} = %s")
                params.append(value.strip() if isinstance(value, str) else value)

        set_parts.append("updated_at = NOW()")
        params.append(item_id)

        with self._connection() as conn:
            with conn.cursor() as cur:
                cur.execute(
                    f"""
                    UPDATE service_items
                    SET {', '.join(set_parts)}
                    WHERE id = %s
                    RETURNING id, title, category, owner, status, priority, notes, created_at, updated_at;
                    """,
                    params,
                )
                return cur.fetchone()

    def delete_item(self, item_id: int) -> bool:
        with self._connection() as conn:
            with conn.cursor() as cur:
                cur.execute("DELETE FROM service_items WHERE id = %s RETURNING id;", (item_id,))
                return cur.fetchone() is not None

    def get_summary(self) -> dict[str, int]:
        with self._connection() as conn:
            with conn.cursor() as cur:
                cur.execute(
                    """
                    SELECT
                        COUNT(*)::INT AS total,
                        COUNT(*) FILTER (WHERE status = 'Open')::INT AS open,
                        COUNT(*) FILTER (WHERE status = 'In Progress')::INT AS in_progress,
                        COUNT(*) FILTER (WHERE status = 'Resolved')::INT AS resolved,
                        COUNT(*) FILTER (WHERE priority = 'Critical' AND status <> 'Resolved')::INT AS critical_open
                    FROM service_items;
                    """
                )
                row = cur.fetchone()
                return dict(row) if row else {"total": 0, "open": 0, "in_progress": 0, "resolved": 0, "critical_open": 0}
