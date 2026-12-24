"""Pydantic request and response schemas for the CloudTrack API."""

from __future__ import annotations

from datetime import datetime
from typing import Literal, Optional

from pydantic import BaseModel, Field

CategoryType = Literal["Compute", "Networking", "Database", "Security", "Storage", "Incident"]
StatusType = Literal["Open", "In Progress", "Resolved"]
PriorityType = Literal["Low", "Medium", "High", "Critical"]


class ItemCreate(BaseModel):
    title: str = Field(..., min_length=3, max_length=120, description="Short operational asset or ticket title.")
    category: CategoryType = Field(..., description="AWS / infrastructure category.")
    owner: str = Field(..., min_length=2, max_length=80, description="Responsible team or engineer.")
    status: StatusType = Field(default="Open", description="Current operational status.")
    priority: PriorityType = Field(default="Medium", description="Operational urgency.")
    notes: str = Field(default="", max_length=1000, description="Optional technical notes or remediation details.")


class ItemUpdate(BaseModel):
    title: Optional[str] = Field(default=None, min_length=3, max_length=120)
    category: Optional[CategoryType] = None
    owner: Optional[str] = Field(default=None, min_length=2, max_length=80)
    status: Optional[StatusType] = None
    priority: Optional[PriorityType] = None
    notes: Optional[str] = Field(default=None, max_length=1000)


class ItemOut(BaseModel):
    id: int
    title: str
    category: str
    owner: str
    status: str
    priority: str
    notes: str
    created_at: datetime
    updated_at: datetime


class SummaryOut(BaseModel):
    total: int
    open: int
    in_progress: int
    resolved: int
    critical_open: int


class HealthOut(BaseModel):
    status: str
    service: str
    environment: str
    hostname: str
    timestamp: datetime


class DBHealthOut(BaseModel):
    status: str
    database: str
    ssl_in_use: bool
    server_version: str
    timestamp: datetime
