from fastapi import APIRouter, Depends, HTTPException, Query, UploadFile, File
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy import select, desc
from typing import Optional, List
import os
import tempfile
import logging

from app.core.database import get_db
from app.middleware.auth import get_current_user
from app.models.user import User
from app.models.analysis import Analysis
from app.models.recording import Recording
from app.schemas.analysis import AnalysisOut
from app.services.whisper_service import whisper_service
from app.services.ai_service import ai_service

logger = logging.getLogger(__name__)

router = APIRouter(prefix="/analysis", tags=["Analysis"])


@router.post("/oneshot", summary="One-shot analysis (local mode, nothing stored)")
async def analyze_oneshot(file: UploadFile = File(...)):
    """
    Local mode only: upload audio, transcribe + analyze, and return the result directly.
    The server stores neither the file nor the result; the file stays on the user's device.
    """
    allowed = {".mp3", ".wav", ".opus", ".ogg", ".m4a", ".aac", ".flac", ".pcm"}
    ext = os.path.splitext(file.filename or "")[1].lower()
    if ext not in allowed:
        raise HTTPException(status_code=400, detail=f"Unsupported format: {ext}")

    # Write a temp file
    tmp_path = None
    try:
        with tempfile.NamedTemporaryFile(delete=False, suffix=ext) as tmp:
            content = await file.read()
            tmp.write(content)
            tmp_path = tmp.name

        # Transcribe
        tr = await whisper_service.transcribe(tmp_path)
        transcript = tr.get("text", "")

        # Analyze
        analysis = await ai_service.analyze_transcript(transcript)

        return {
            "transcript": transcript,
            "language": tr.get("language"),
            "duration": tr.get("duration", 0),
            "insight": analysis.get("insight"),
            "summary": analysis.get("summary"),
            "key_points": analysis.get("key_points", []),
            "action_items": analysis.get("action_items", []),
            "tags": analysis.get("tags", []),
            "category": analysis.get("category"),
            "people_mentioned": analysis.get("people_mentioned", []),
            "places_mentioned": analysis.get("places_mentioned", []),
            "reminders": analysis.get("reminders", []),
            "sentiment": analysis.get("sentiment"),
            "importance": analysis.get("importance", 3),
            "status": analysis.get("status", "done"),
        }
    except Exception as e:
        logger.error(f"oneshot analyze failed: {e}")
        raise HTTPException(status_code=500, detail=f"Analysis failed: {e}")
    finally:
        if tmp_path and os.path.exists(tmp_path):
            os.remove(tmp_path)


@router.get("/recording/{recording_id}", response_model=AnalysisOut, summary="Get analysis for a recording")
async def get_analysis(
    recording_id: str,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    # Verify ownership
    rec_result = await db.execute(
        select(Recording).where(
            Recording.id == recording_id,
            Recording.user_id == current_user.id,
        )
    )
    recording = rec_result.scalar_one_or_none()
    if not recording:
        raise HTTPException(status_code=404, detail="Recording not found")

    result = await db.execute(
        select(Analysis).where(Analysis.recording_id == recording_id)
    )
    analysis = result.scalar_one_or_none()
    if not analysis:
        raise HTTPException(status_code=404, detail="Analysis not found yet")
    return analysis


@router.get("/recent", summary="List recent analyses")
async def list_recent_analyses(
    limit: int = Query(20, ge=1, le=100),
    category: Optional[str] = None,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    # Join with recordings to filter by user
    query = (
        select(Analysis)
        .join(Recording, Analysis.recording_id == Recording.id)
        .where(Recording.user_id == current_user.id, Analysis.status == "done")
    )
    if category:
        query = query.where(Analysis.category == category)

    query = query.order_by(desc(Analysis.created_at)).limit(limit)
    result = await db.execute(query)
    analyses = result.scalars().all()
    return analyses


@router.get("/reminders", summary="List all reminders")
async def get_reminders(
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    query = (
        select(Analysis.reminders, Analysis.recording_id, Analysis.created_at)
        .join(Recording, Analysis.recording_id == Recording.id)
        .where(
            Recording.user_id == current_user.id,
            Analysis.status == "done",
            Analysis.reminders != [],
        )
        .order_by(desc(Analysis.created_at))
        .limit(50)
    )
    result = await db.execute(query)
    rows = result.all()

    reminders = []
    for row in rows:
        if row.reminders:
            for r in row.reminders:
                reminders.append({
                    **r,
                    "recording_id": row.recording_id,
                    "created_at": str(row.created_at),
                })
    return {"reminders": reminders}


@router.get("/action-items", summary="List all action items")
async def get_action_items(
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    query = (
        select(Analysis.action_items, Analysis.recording_id, Analysis.created_at)
        .join(Recording, Analysis.recording_id == Recording.id)
        .where(
            Recording.user_id == current_user.id,
            Analysis.status == "done",
        )
        .order_by(desc(Analysis.created_at))
        .limit(100)
    )
    result = await db.execute(query)
    rows = result.all()

    action_items = []
    for row in rows:
        if row.action_items:
            for item in row.action_items:
                action_items.append({
                    **item,
                    "recording_id": row.recording_id,
                    "created_at": str(row.created_at),
                })
    return {"action_items": action_items}


@router.get("/stats", summary="Get analysis stats")
async def get_stats(
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    from sqlalchemy import func
    # Total recordings
    rec_result = await db.execute(
        select(func.count(Recording.id)).where(
            Recording.user_id == current_user.id,
            Recording.is_deleted == False,
        )
    )
    total_recordings = rec_result.scalar()

    # Total analyzed
    analyzed_result = await db.execute(
        select(func.count(Analysis.id))
        .join(Recording, Analysis.recording_id == Recording.id)
        .where(Recording.user_id == current_user.id, Analysis.status == "done")
    )
    total_analyzed = analyzed_result.scalar()

    # Category breakdown
    cat_result = await db.execute(
        select(Analysis.category, func.count(Analysis.id))
        .join(Recording, Analysis.recording_id == Recording.id)
        .where(Recording.user_id == current_user.id, Analysis.status == "done")
        .group_by(Analysis.category)
    )
    categories = {row[0]: row[1] for row in cat_result.all() if row[0]}

    return {
        "total_recordings": total_recordings,
        "total_analyzed": total_analyzed,
        "ai_quota_used": current_user.ai_quota_used,
        "plan": current_user.plan,
        "categories": categories,
    }
