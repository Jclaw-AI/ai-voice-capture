from pydantic import BaseModel
from typing import Optional, List, Any
from datetime import datetime


class AnalysisOut(BaseModel):
    id: str
    recording_id: str
    insight: Optional[str] = None
    summary: Optional[str]
    key_points: List[str]
    action_items: List[dict]
    tags: List[str]
    category: Optional[str]
    people_mentioned: List[str]
    places_mentioned: List[str]
    key_numbers: List[str]
    risks: List[str]
    reminders: List[dict]
    commitments: List[dict] = []
    sentiment: Optional[str]
    importance: int
    model_used: Optional[str]
    tokens_used: int
    status: str
    created_at: datetime

    class Config:
        from_attributes = True


class AnalysisTrigger(BaseModel):
    recording_id: str
    force: bool = False   # force re-analyze even if already done


class DeviceSchema(BaseModel):
    id: str
    device_name: str
    device_uuid: str
    is_active: bool
    last_sync_at: Optional[datetime]
    battery_level: Optional[str]
    firmware_version: Optional[str] = None
    mac_address: Optional[str] = None
    created_at: datetime

    class Config:
        from_attributes = True


class DeviceCreate(BaseModel):
    device_name: str
    device_uuid: str
    mac_address: Optional[str] = None
    firmware_version: Optional[str] = None
    battery_level: Optional[str] = None
