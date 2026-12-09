from fastapi import APIRouter, Depends, HTTPException, UploadFile, File, BackgroundTasks, Query
from fastapi.responses import FileResponse
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy import select, func, desc
from typing import Optional
import asyncio

from app.core.database import get_db
from app.middleware.auth import get_current_user
from app.models.user import User
from app.models.recording import Recording
from app.models.device import Device
from app.schemas.recording import RecordingOut, RecordingList, SpeakerLabelsUpdate
from pydantic import BaseModel
from app.services.storage_service import storage_service
from app.services.pipeline_service import pipeline_service

router = APIRouter(prefix="/recordings", tags=["Recordings"])


@router.post("/upload", response_model=RecordingOut, summary="Upload a recording")
async def upload_recording(
    background_tasks: BackgroundTasks,
    file: UploadFile = File(...),
    device_id: Optional[str] = None,
    recorded_at: Optional[str] = None,
    device_file_id: Optional[str] = None,
    scene: Optional[str] = "general",
    source: Optional[str] = None,   # app / import / device
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    # Idempotent: if this user already uploaded the same device file ID, return it without re-storing or re-analyzing
    if device_file_id:
        dup = await db.execute(
            select(Recording).where(
                Recording.user_id == current_user.id,
                Recording.device_file_id == device_file_id,
                Recording.is_deleted == False,
            )
        )
        existing = dup.scalar_one_or_none()
        if existing:
            return existing

    # Validate file type
    allowed = {".mp3", ".wav", ".opus", ".ogg", ".m4a", ".aac", ".flac", ".pcm"}
    import os
    ext = os.path.splitext(file.filename or "")[1].lower()
    if ext not in allowed:
        raise HTTPException(status_code=400, detail=f"Unsupported format: {ext}")

    # Save file
    file_info = await storage_service.save_upload(file, current_user.id)

    # Validate device if provided
    if device_id:
        result = await db.execute(
            select(Device).where(Device.id == device_id, Device.user_id == current_user.id)
        )
        device = result.scalar_one_or_none()
        if not device:
            device_id = None

    # Create recording record
    from datetime import datetime
    rec_time = None
    if recorded_at:
        try:
            rec_time = datetime.fromisoformat(recorded_at)
        except ValueError:
            pass

    recording = Recording(
        user_id=current_user.id,
        device_id=device_id,
        file_name=file_info["file_name"],
        file_path=file_info["file_path"],
        file_size=file_info["file_size"],
        format=file_info["format"],
        recorded_at=rec_time,
        device_file_id=device_file_id,
        scene=scene or "general",
        status="uploaded",
        sync_source=(source if source in ("device", "app", "import")
                     else ("device" if device_file_id else "app")),
    )
    db.add(recording)
    await db.commit()
    await db.refresh(recording)

    # Trigger AI pipeline in background
    background_tasks.add_task(pipeline_service.process_recording, recording.id)

    return recording


@router.get("/", response_model=RecordingList, summary="List recordings")
async def list_recordings(
    page: int = Query(1, ge=1),
    size: int = Query(20, ge=1, le=100),
    status: Optional[str] = None,
    device_id: Optional[str] = None,
    search: Optional[str] = None,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    query = select(Recording).where(
        Recording.user_id == current_user.id,
        Recording.is_deleted == False,
    )
    if status:
        query = query.where(Recording.status == status)
    if device_id:
        query = query.where(Recording.device_id == device_id)
    if search:
        query = query.where(Recording.transcript.ilike(f"%{search}%"))

    # Count
    count_result = await db.execute(select(func.count()).select_from(query.subquery()))
    total = count_result.scalar()

    # Paginate
    query = query.order_by(desc(Recording.created_at))
    query = query.offset((page - 1) * size).limit(size)
    result = await db.execute(query)
    recordings = result.scalars().all()

    return RecordingList(total=total, items=recordings)


@router.get("/{recording_id}", response_model=RecordingOut, summary="Get a recording")
async def get_recording(
    recording_id: str,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    result = await db.execute(
        select(Recording).where(
            Recording.id == recording_id,
            Recording.user_id == current_user.id,
        )
    )
    recording = result.scalar_one_or_none()
    if not recording:
        raise HTTPException(status_code=404, detail="Recording not found")
    return recording


@router.get("/{recording_id}/download", summary="Download recording file")
async def download_recording(
    recording_id: str,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    result = await db.execute(
        select(Recording).where(
            Recording.id == recording_id,
            Recording.user_id == current_user.id,
        )
    )
    recording = result.scalar_one_or_none()
    if not recording:
        raise HTTPException(status_code=404, detail="Recording not found")

    file_path = storage_service.get_file_path(recording.file_path)
    return FileResponse(
        path=str(file_path),
        filename=recording.file_name,
        media_type="application/octet-stream",
    )


@router.post("/{recording_id}/reanalyze", response_model=RecordingOut, summary="Re-analyze a recording")
async def reanalyze_recording(
    recording_id: str,
    background_tasks: BackgroundTasks,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    result = await db.execute(
        select(Recording).where(
            Recording.id == recording_id,
            Recording.user_id == current_user.id,
        )
    )
    recording = result.scalar_one_or_none()
    if not recording:
        raise HTTPException(status_code=404, detail="Recording not found")

    recording.status = "uploaded"
    await db.commit()
    background_tasks.add_task(pipeline_service.process_recording, recording.id)
    return recording


@router.patch("/{recording_id}/favorite", response_model=RecordingOut, summary="Toggle favorite")
async def toggle_favorite(
    recording_id: str,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    result = await db.execute(
        select(Recording).where(
            Recording.id == recording_id,
            Recording.user_id == current_user.id,
        )
    )
    recording = result.scalar_one_or_none()
    if not recording:
        raise HTTPException(status_code=404, detail="Recording not found")
    recording.is_favorite = not recording.is_favorite
    await db.commit()
    return recording


class TranscriptUpdate(BaseModel):
    transcript: str


@router.put("/{recording_id}/transcript", response_model=RecordingOut, summary="Edit transcript")
async def update_transcript(
    recording_id: str,
    body: TranscriptUpdate,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    result = await db.execute(
        select(Recording).where(Recording.id == recording_id, Recording.user_id == current_user.id)
    )
    recording = result.scalar_one_or_none()
    if not recording:
        raise HTTPException(status_code=404, detail="Recording not found")
    recording.transcript = body.transcript
    await db.commit()
    await db.refresh(recording)
    return recording


@router.put("/{recording_id}/speakers", response_model=RecordingOut, summary="Set speaker names")
async def set_speaker_labels(
    recording_id: str,
    body: SpeakerLabelsUpdate,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """Set the speaker id -> name mapping, e.g. {"1": "Tanaka"}. An empty string clears that speaker's name."""
    result = await db.execute(
        select(Recording).where(
            Recording.id == recording_id,
            Recording.user_id == current_user.id,
        )
    )
    recording = result.scalar_one_or_none()
    if not recording:
        raise HTTPException(status_code=404, detail="Recording not found")

    labels = dict(recording.speaker_labels or {})
    for k, v in (body.labels or {}).items():
        name = (v or "").strip()
        if name:
            labels[str(k)] = name
        else:
            labels.pop(str(k), None)
    recording.speaker_labels = labels
    # Speakers confirmed/corrected by the user leave the unconfirmed auto-label set
    touched = {str(k) for k in (body.labels or {}).keys()}
    recording.auto_speakers = [n for n in (recording.auto_speakers or []) if n not in touched]
    # Make SQLAlchemy detect the JSON change
    from sqlalchemy.orm.attributes import flag_modified
    flag_modified(recording, "speaker_labels")
    flag_modified(recording, "auto_speakers")
    await db.commit()
    await db.refresh(recording)

    # Voiceprints: create/update profiles only for speakers confirmed/corrected now (self-learning)
    changed = {str(k): (v or "").strip() for k, v in (body.labels or {}).items() if (v or "").strip()}
    if changed:
        try:
            from app.services.voiceprint_service import voiceprint_service
            await voiceprint_service.enroll_from_recording(db, recording, changed)
        except Exception:
            pass

    return recording


@router.delete("/{recording_id}", summary="Delete a recording")
async def delete_recording(
    recording_id: str,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    result = await db.execute(
        select(Recording).where(
            Recording.id == recording_id,
            Recording.user_id == current_user.id,
        )
    )
    recording = result.scalar_one_or_none()
    if not recording:
        raise HTTPException(status_code=404, detail="Recording not found")

    # Soft delete
    recording.is_deleted = True
    await db.commit()
    return {"message": "Deleted successfully"}
