from sqlalchemy import Column, String, Integer, DateTime, ForeignKey, Boolean, Float, JSON
from sqlalchemy.orm import relationship
from sqlalchemy.sql import func
from app.core.database import Base
import uuid


class Recording(Base):
    __tablename__ = "recordings"

    id = Column(String, primary_key=True, default=lambda: str(uuid.uuid4()))
    user_id = Column(String, ForeignKey("users.id"), nullable=False)
    device_id = Column(String, ForeignKey("devices.id"), nullable=True)

    # File info
    file_name = Column(String, nullable=False)
    file_path = Column(String, nullable=False)
    file_size = Column(Integer, default=0)         # bytes
    duration = Column(Float, default=0.0)          # seconds
    format = Column(String, default="opus")        # opus, pcm, wav, mp3

    # Device metadata
    device_file_id = Column(String, nullable=True)  # per-file id from the source device (external_id); used for de-duplication
    recorded_at = Column(DateTime(timezone=True), nullable=True)

    # Status
    status = Column(String, default="uploaded")
    # uploaded -> transcribing -> transcribed -> analyzing -> done -> error
    sync_source = Column(String, default="app")    # app (phone mic) / import (file) / device (external device via /ingest)
    scene = Column(String, default="general")       # Analysis scene: general/sales/meeting/schedule

    # Transcript
    transcript = Column(String, nullable=True)
    transcript_language = Column(String, nullable=True)
    segments = Column(JSON, default=[])   # Voice segments [{start,end}] in seconds (for voice-only playback)
    transcript_sentences = Column(JSON, default=list)  # Sentence-level [{text,start,end,speaker}] (tap-to-seek / source tracing)
    # Speakers
    speaker_labels = Column(JSON, default=dict)    # {"1": "Tanaka", "2": "Suzuki"} speaker id -> name
    speaker_segments = Column(JSON, default=dict)  # {"1": [{start,end}], ...} per-speaker segments (used to cut audio for voiceprints)
    auto_speakers = Column(JSON, default=list)     # ["1"] speaker ids auto-labeled by voiceprint, not yet confirmed by the user

    # Flags
    is_deleted = Column(Boolean, default=False)
    is_favorite = Column(Boolean, default=False)

    created_at = Column(DateTime(timezone=True), server_default=func.now())
    updated_at = Column(DateTime(timezone=True), onupdate=func.now())

    user = relationship("User", back_populates="recordings")
    device = relationship("Device", back_populates="recordings")
    analysis = relationship("Analysis", back_populates="recording", uselist=False)
