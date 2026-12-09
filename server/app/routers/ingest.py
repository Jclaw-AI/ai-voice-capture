"""
Recording sources: external device ingest.

Phone-mic and file-import recordings come in through POST /recordings/upload.
Anything else (a recorder you bought that exposes its files, a folder on a NAS,
your own firmware) sends audio here through a small adapter. See adapters/ in the repo.

This repository ships no vendor drivers: the adapter is responsible for getting the
audio file off the device; this endpoint only receives a standard audio file.
"""
import os
from datetime import datetime
from typing import Optional

from fastapi import APIRouter, BackgroundTasks, Depends, File, Form, HTTPException, UploadFile
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.database import get_db
from app.middleware.auth import get_current_user
from app.models.device import Device
from app.models.recording import Recording
from app.models.user import User
from app.services.pipeline_service import pipeline_service
from app.services.storage_service import storage_service

router = APIRouter(prefix="/ingest", tags=["Ingest (external devices)"])

ALLOWED_EXT = {".mp3", ".wav", ".opus", ".ogg", ".m4a", ".aac", ".flac"}
SCENES = {"general", "sales", "meeting", "schedule"}


@router.post("", summary="Upload a recording from an external device adapter")
async def ingest_recording(
    background_tasks: BackgroundTasks,
    file: UploadFile = File(..., description="Standard audio file (wav / mp3 / m4a / ogg / opus / flac / aac)"),
    device_id: str = Form(..., description="Stable identifier for the device, chosen by the adapter"),
    device_name: Optional[str] = Form(None, description="Display name, e.g. 'Desk recorder'"),
    external_id: Optional[str] = Form(None, description="Per-file id on the device; makes uploads idempotent"),
    recorded_at: Optional[str] = Form(None, description="ISO 8601 time the recording started"),
    duration: Optional[float] = Form(None, description="Seconds, if known"),
    scene: Optional[str] = Form("general", description="general / sales / meeting / schedule"),
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    ext = os.path.splitext(file.filename or "")[1].lower()
    if ext not in ALLOWED_EXT:
        raise HTTPException(status_code=400, detail=f"Unsupported format: {ext or '(none)'}")

    # Idempotency: the same device file is only stored and analysed once.
    if external_id:
        existing = (await db.execute(
            select(Recording).where(
                Recording.user_id == current_user.id,
                Recording.device_file_id == external_id,
                Recording.is_deleted == False,  # noqa: E712
            )
        )).scalar_one_or_none()
        if existing:
            return {"recording_id": existing.id, "status": existing.status, "skipped": True}

    # Register the device on first contact.
    device = (await db.execute(
        select(Device).where(Device.user_id == current_user.id, Device.device_uuid == device_id)
    )).scalar_one_or_none()
    if not device:
        device = Device(user_id=current_user.id, device_uuid=device_id, device_name=device_name or device_id)
        db.add(device)
        await db.flush()
    elif device_name:
        device.device_name = device_name

    file_info = await storage_service.save_upload(file, current_user.id)

    rec_time = None
    if recorded_at:
        try:
            rec_time = datetime.fromisoformat(recorded_at.replace("Z", "+00:00"))
        except ValueError:
            pass

    recording = Recording(
        user_id=current_user.id,
        device_id=device.id,
        device_file_id=external_id,
        file_name=file_info["file_name"],
        file_path=file_info["file_path"],
        file_size=file_info["file_size"],
        format=file_info["format"],
        duration=duration or 0.0,
        recorded_at=rec_time,
        scene=scene if scene in SCENES else "general",
        status="uploaded",
        sync_source="device",
    )
    db.add(recording)
    device.last_sync_at = func.now()
    await db.commit()
    await db.refresh(recording)

    background_tasks.add_task(pipeline_service.process_recording, recording.id)
    return {"recording_id": recording.id, "status": recording.status, "skipped": False}
