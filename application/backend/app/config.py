"""Runtime configuration loader with AWS Secrets Manager integration."""

from __future__ import annotations

import json
import logging
import os
import time
from dataclasses import dataclass
from typing import Optional

import boto3
from botocore.exceptions import BotoCoreError, ClientError

logger = logging.getLogger("cloudtrack.config")


@dataclass(frozen=True)
class DatabaseConfig:
    host: str
    port: int
    dbname: str
    user: str
    password: str
    sslmode: str


class Settings:
    """Centralized application settings. Never hardcodes credentials."""

    def __init__(self) -> None:
        self.app_env: str = os.getenv("APP_ENV", "local")
        self.aws_region: str = os.getenv("AWS_REGION", "us-east-1")
        self.db_secret_arn: Optional[str] = os.getenv("DB_SECRET_ARN") or None
        self.db_host: str = os.getenv("DB_HOST", "localhost")
        self.db_port: int = int(os.getenv("DB_PORT", "5432"))
        self.db_name: str = os.getenv("DB_NAME", "cloudtrack")
        self.db_sslmode: str = os.getenv(
            "DB_SSLMODE",
            "require" if self.db_secret_arn else "prefer",
        )
        self._cached_secret: Optional[dict[str, str]] = None
        self._cache_expires_at: float = 0.0
        self._cache_ttl_seconds: int = 300

    def _fetch_secret_from_aws(self) -> dict[str, str]:
        now = time.monotonic()
        if self._cached_secret is not None and now < self._cache_expires_at:
            return self._cached_secret

        assert self.db_secret_arn is not None
        client = boto3.client("secretsmanager", region_name=self.aws_region)
        try:
            response = client.get_secret_value(SecretId=self.db_secret_arn)
            secret_string = response.get("SecretString")
            if not secret_string:
                raise RuntimeError("Secrets Manager returned an empty SecretString.")
            parsed = json.loads(secret_string)
            self._cached_secret = parsed
            self._cache_expires_at = now + self._cache_ttl_seconds
            logger.info("Loaded database credentials from AWS Secrets Manager.")
            return parsed
        except (ClientError, BotoCoreError, json.JSONDecodeError) as exc:
            logger.error("Failed to retrieve database secret from AWS Secrets Manager: %s", type(exc).__name__)
            raise RuntimeError("Unable to load database credentials from AWS Secrets Manager.") from exc

    def get_database_config(self) -> DatabaseConfig:
        if self.db_secret_arn:
            secret = self._fetch_secret_from_aws()
            return DatabaseConfig(
                host=secret.get("host", self.db_host),
                port=int(secret.get("port", self.db_port)),
                dbname=secret.get("dbname", self.db_name),
                user=secret["username"],
                password=secret["password"],
                sslmode=self.db_sslmode,
            )

        # Local development fallback only (e.g., docker-compose)
        user = os.getenv("DB_USER", "")
        password = os.getenv("DB_PASSWORD", "")
        if not user or not password:
            raise RuntimeError("Database credentials not configured (set DB_SECRET_ARN or local DB_USER/DB_PASSWORD).")
        return DatabaseConfig(
            host=self.db_host,
            port=self.db_port,
            dbname=self.db_name,
            user=user,
            password=password,
            sslmode=self.db_sslmode,
        )
