from sqlalchemy import Column, String, Integer, DateTime, ForeignKey, JSON, UniqueConstraint
from sqlalchemy.sql import func
from app.core.database import Base
import uuid


class VoiceProfile(Base):
    """User's voiceprint profile: name -> averaged embedding. Used to identify speakers across recordings."""
    __tablename__ = "voice_profiles"
    __table_args__ = (UniqueConstraint("user_id", "name", name="uq_voiceprofile_user_name"),)

    id = Column(String, primary_key=True, default=lambda: str(uuid.uuid4()))
    user_id = Column(String, ForeignKey("users.id"), nullable=False, index=True)
    name = Column(String, nullable=False)              # Person's name
    embedding = Column(JSON, nullable=False)           # 192-dim vector (averaged)
    sample_count = Column(Integer, default=1)          # Number of samples enrolled (for incremental averaging)
    sample_path = Column(String, nullable=True)        # Sample audio clip path (for the user to review)

    created_at = Column(DateTime(timezone=True), server_default=func.now())
    updated_at = Column(DateTime(timezone=True), onupdate=func.now())
