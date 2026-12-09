from sqlalchemy import Column, String, Text, DateTime
from sqlalchemy.sql import func
from app.core.database import Base


class LegalDoc(Base):
    """Legal/policy documents (privacy policy, terms of service, etc.), editable in the admin console."""
    __tablename__ = "legal_docs"

    slug = Column(String, primary_key=True)   # privacy / terms
    title = Column(String, nullable=False)
    content = Column(Text, nullable=False, default="")
    updated_at = Column(DateTime(timezone=True), server_default=func.now(), onupdate=func.now())
