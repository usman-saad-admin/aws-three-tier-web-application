"""CloudTrack FastAPI application entrypoint."""

from __future__ import annotations

import json
import logging
import socket
from contextlib import asynccontextmanager
from datetime import datetime, timezone
from typing import Any, Optional

from fastapi import Depends, FastAPI, HTTPException, Query, Request, Response, status
from fastapi.responses import JSONResponse

from app.config import Settings
from app.database import PostgresRepository
from app.schemas import DBHealthOut, HealthOut, ItemCreate, ItemOut, ItemUpdate, SummaryOut


class JsonFormatter(logging.Formatter):
    """Structured JSON log formatter suitable for Docker awslogs -> CloudWatch Logs."""

    def format(self, record: logging.LogRecord) -> str:
        payload = {
            "timestamp": datetime.now(timezone.utc).isoformat(),
            "level": record.levelname,
            "logger": record.name,
            "message": record.getMessage(),
        }
        return json.dumps(payload)


def configure_logging() -> None:
    handler = logging.StreamHandler()
    handler.setFormatter(JsonFormatter())
    root = logging.getLogger()
    root.handlers = [handler]
    root.setLevel(logging.INFO)


configure_logging()
logger = logging.getLogger("cloudtrack.api")

settings = Settings()
default_repository = PostgresRepository(settings)


def get_repository() -> Any:
    return default_repository


@asynccontextmanager
async def lifespan(_app: FastAPI):
    try:
        default_repository.init_schema()
    except Exception as exc:
        # Keep container alive so ALB /api/health reports liveness while /api/health/db flags DB readiness
        logger.warning("Deferred database schema init on startup: %s", type(exc).__name__)
    yield


app = FastAPI(
    title="CloudTrack Operations & Asset Portal API",
    version="1.0.0",
    docs_url="/api/docs",
    openapi_url="/api/openapi.json",
    lifespan=lifespan,
)


@app.exception_handler(Exception)
async def unhandled_exception_handler(_request: Request, exc: Exception) -> JSONResponse:
    logger.error("Unhandled API error: %s", type(exc).__name__)
    return JSONResponse(
        status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
        content={"error": "Internal Server Error", "detail": "An unexpected error occurred."},
    )


@app.get("/api/health", response_model=HealthOut, tags=["Health"])
def liveness_check() -> HealthOut:
    """Fast liveness probe polled by the Application Load Balancer Target Group."""
    return HealthOut(
        status="healthy",
        service="cloudtrack-api",
        environment=settings.app_env,
        hostname=socket.gethostname(),
        timestamp=datetime.now(timezone.utc),
    )


@app.get("/api/health/db", response_model=DBHealthOut, tags=["Health"])
def readiness_db_check(repo: Any = Depends(get_repository)) -> DBHealthOut:
    """Readiness probe verifying live Amazon RDS PostgreSQL connectivity and TLS state."""
    try:
        info = repo.check_health()
        return DBHealthOut(
            status="connected",
            database=info["database"],
            ssl_in_use=info["ssl_in_use"],
            server_version=info["server_version"],
            timestamp=datetime.now(timezone.utc),
        )
    except Exception as exc:
        logger.error("Database readiness check failed: %s", type(exc).__name__)
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Database connectivity check failed.",
        ) from exc


@app.get("/api/summary", response_model=SummaryOut, tags=["Operations"])
def get_summary(repo: Any = Depends(get_repository)) -> SummaryOut:
    return SummaryOut(**repo.get_summary())


@app.get("/api/items", response_model=list[ItemOut], tags=["Operations"])
def list_items(
    item_status: Optional[str] = Query(default=None, alias="status"),
    category: Optional[str] = Query(default=None),
    search: Optional[str] = Query(default=None, max_length=100),
    repo: Any = Depends(get_repository),
) -> list[ItemOut]:
    rows = repo.list_items(status=item_status, category=category, search=search)
    return [ItemOut(**row) for row in rows]


@app.get("/api/items/{item_id}", response_model=ItemOut, tags=["Operations"])
def get_item(item_id: int, repo: Any = Depends(get_repository)) -> ItemOut:
    row = repo.get_item(item_id)
    if not row:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Item not found.")
    return ItemOut(**row)


@app.post("/api/items", response_model=ItemOut, status_code=status.HTTP_201_CREATED, tags=["Operations"])
def create_item(payload: ItemCreate, repo: Any = Depends(get_repository)) -> ItemOut:
    row = repo.create_item(payload)
    return ItemOut(**row)


@app.patch("/api/items/{item_id}", response_model=ItemOut, tags=["Operations"])
def update_item(item_id: int, payload: ItemUpdate, repo: Any = Depends(get_repository)) -> ItemOut:
    row = repo.update_item(item_id, payload)
    if not row:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Item not found.")
    return ItemOut(**row)


@app.delete(
    "/api/items/{item_id}",
    status_code=status.HTTP_204_NO_CONTENT,
    response_class=Response,
    tags=["Operations"],
)
def delete_item(item_id: int, repo: Any = Depends(get_repository)) -> Response:
    deleted = repo.delete_item(item_id)
    if not deleted:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Item not found.")
    return Response(status_code=status.HTTP_204_NO_CONTENT)
