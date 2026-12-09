from sqlalchemy import Column, String, DateTime, ForeignKey
from sqlalchemy.sql import func
from app.core.database import Base
import uuid


class GlossaryTerm(Base):
    """Personal glossary: corrects commonly misrecognized words in transcripts (wrong -> right)."""
    __tablename__ = "glossary_terms"

    id = Column(String, primary_key=True, default=lambda: str(uuid.uuid4()))
    user_id = Column(String, ForeignKey("users.id"), nullable=False, index=True)
    wrong = Column(String, nullable=False)   # Misrecognized form
    right = Column(String, nullable=False)    # Correct form
    created_at = Column(DateTime(timezone=True), server_default=func.now())


class InsightFeedback(Base):
    """Thumbs up/down feedback on AI insight items (for later calibration)."""
    __tablename__ = "insight_feedback"

    id = Column(String, primary_key=True, default=lambda: str(uuid.uuid4()))
    user_id = Column(String, ForeignKey("users.id"), nullable=False, index=True)
    item_key = Column(String, nullable=False)   # Item identifier (e.g. todo key / text hash)
    vote = Column(String, nullable=False)        # up / down
    created_at = Column(DateTime(timezone=True), server_default=func.now())
