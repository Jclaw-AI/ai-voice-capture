from sqlalchemy import Column, String, DateTime, ForeignKey, JSON, Text, Integer
from sqlalchemy.orm import relationship
from sqlalchemy.sql import func
from app.core.database import Base
import uuid


class Analysis(Base):
    __tablename__ = "analyses"

    id = Column(String, primary_key=True, default=lambda: str(uuid.uuid4()))
    recording_id = Column(String, ForeignKey("recordings.id"), nullable=False, unique=True)

    # AI Results
    insight = Column(Text, nullable=True)           # Narrative overview with context
    summary = Column(Text, nullable=True)           # Core summary
    key_points = Column(JSON, default=[])           # Key points
    action_items = Column(JSON, default=[])         # Action items
    tags = Column(JSON, default=[])                 # Auto-generated tags
    category = Column(String, nullable=True)        # meeting/learning/idea/personal
    people_mentioned = Column(JSON, default=[])     # People mentioned
    places_mentioned = Column(JSON, default=[])     # Places mentioned
    key_numbers = Column(JSON, default=[])          # Key numbers / data
    risks = Column(JSON, default=[])                # Risks
    reminders = Column(JSON, default=[])            # Reminders [{content, due_time}]
    commitments = Column(JSON, default=[])          # Commitments [{who,to,content,due_iso}]
    sentiment = Column(String, nullable=True)       # positive/neutral/negative
    importance = Column(Integer, default=3)         # Importance score 1-5

    # Model info
    model_used = Column(String, nullable=True)
    tokens_used = Column(Integer, default=0)
    analysis_duration = Column(Integer, default=0)  # ms

    # Status
    status = Column(String, default="pending")      # pending/running/done/error
    error_message = Column(String, nullable=True)

    created_at = Column(DateTime(timezone=True), server_default=func.now())
    updated_at = Column(DateTime(timezone=True), onupdate=func.now())

    recording = relationship("Recording", back_populates="analysis")
