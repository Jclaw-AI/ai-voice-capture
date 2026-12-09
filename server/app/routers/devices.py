from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy import select
from datetime import datetime, timezone

from app.core.database import get_db
from app.middleware.auth import get_current_user
from app.models.user import User
from app.models.device import Device
from app.models.recording import Recording
from app.schemas.analysis import DeviceSchema, DeviceCreate

router = APIRouter(prefix="/devices", tags=["Devices"])


@router.post("/register", response_model=DeviceSchema, summary="Register a device")
async def register_device(
    device_in: DeviceCreate,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    # Check if already exists
    result = await db.execute(
        select(Device).where(
            Device.user_id == current_user.id,
            Device.device_uuid == device_in.device_uuid,
        )
    )
    existing = result.scalar_one_or_none()
    if existing:
        # Idempotent: refresh mutable fields
        if device_in.mac_address:
            existing.mac_address = device_in.mac_address
        if device_in.firmware_version:
            existing.firmware_version = device_in.firmware_version
        if device_in.battery_level:
            existing.battery_level = device_in.battery_level
        existing.is_active = True
        await db.commit()
        await db.refresh(existing)
        return existing

    device = Device(
        user_id=current_user.id,
        device_name=device_in.device_name,
        device_uuid=device_in.device_uuid,
        mac_address=device_in.mac_address,
        firmware_version=device_in.firmware_version,
        battery_level=device_in.battery_level,
    )
    db.add(device)
    await db.commit()
    await db.refresh(device)
    return device


@router.get("/", response_model=list[DeviceSchema], summary="List my devices")
async def list_devices(
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    result = await db.execute(
        select(Device).where(Device.user_id == current_user.id, Device.is_active == True)
    )
    return result.scalars().all()


@router.post("/{device_id}/sync-complete", summary="Report sync completion")
async def report_sync_complete(
    device_id: str,
    synced_file_count: int = 0,
    battery_level: str = None,
    firmware_version: str = None,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    result = await db.execute(
        select(Device).where(
            Device.id == device_id,
            Device.user_id == current_user.id,
        )
    )
    device = result.scalar_one_or_none()
    if not device:
        raise HTTPException(status_code=404, detail="Device not found")

    device.last_sync_at = datetime.now(timezone.utc)
    if battery_level:
        device.battery_level = battery_level
    if firmware_version:
        device.firmware_version = firmware_version
    await db.commit()

    return {
        "message": "Sync status updated",
        "device_id": device_id,
        "last_sync_at": device.last_sync_at,
        "synced_files": synced_file_count,
    }


@router.delete("/{device_id}", summary="Delete a device")
async def delete_device(
    device_id: str,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    result = await db.execute(
        select(Device).where(
            Device.id == device_id,
            Device.user_id == current_user.id,
        )
    )
    device = result.scalar_one_or_none()
    if not device:
        raise HTTPException(status_code=404, detail="Device not found")

    device.is_active = False
    await db.commit()
    return {"message": "Device removed"}
