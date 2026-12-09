from pydantic import BaseModel
from typing import Optional, List
from datetime import datetime


class RecordingOut(BaseModel):
    id: str
    file_name: str
    file_size: int
    duration: float
    format: str
    status: str
    sync_source: str
    device_file_id: Optional[str]
    recorded_at: Optional[datetime]
    transcript: Optional[str]
    segments: Optional[list] = []
    transcript_sentences: Optional[list] = []
    speaker_labels: Optional[dict] = {}
    auto_speakers: Optional[list] = []
    is_favorite: bool
    created_at: datetime

    class Config:
        from_attributes = True


class SpeakerLabelsUpdate(BaseModel):
    """Update speaker name mapping {"1": "Tanaka", "2": "Suzuki"}"""
    labels: dict


class RecordingList(BaseModel):
    total: int
    items: List[RecordingOut]

