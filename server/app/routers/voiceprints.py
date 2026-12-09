import os
from fastapi import APIRouter, Depends, HTTPException
from fastapi.responses import FileResponse
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession
from pydantic import BaseModel
from typing import List

from app.core.database import get_db
from app.middleware.auth import get_current_user
from app.models.user import User
from app.models.voice_profile import VoiceProfile

router = APIRouter(prefix="/voiceprints", tags=["Voiceprints"])


class VoiceProfileOut(BaseModel):
    id: str
    name: str
    sample_count: int
    has_sample: bool = False

    class Config:
        from_attributes = True


class VoiceProfileList(BaseModel):
    items: List[VoiceProfileOut]


class RenameProfile(BaseModel):
    name: str


def _to_out(p: VoiceProfile) -> dict:
    return {"id": p.id, "name": p.name, "sample_count": p.sample_count or 0,
            "has_sample": bool(p.sample_path and os.path.exists(p.sample_path))}


@router.get("", response_model=VoiceProfileList, summary="List voiceprint profiles")
async def list_profiles(
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    res = await db.execute(
        select(VoiceProfile).where(VoiceProfile.user_id == current_user.id).order_by(VoiceProfile.name)
    )
    return {"items": [_to_out(p) for p in res.scalars().all()]}


@router.get("/{profile_id}/sample", summary="Play a profile's sample audio")
async def get_sample(
    profile_id: str,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    res = await db.execute(
        select(VoiceProfile).where(VoiceProfile.id == profile_id, VoiceProfile.user_id == current_user.id)
    )
    p = res.scalar_one_or_none()
    if not p or not p.sample_path or not os.path.exists(p.sample_path):
        raise HTTPException(status_code=404, detail="No sample")
    return FileResponse(p.sample_path, media_type="audio/wav", filename=f"{p.name}.wav")


@router.put("/{profile_id}", response_model=VoiceProfileOut, summary="Rename a profile")
async def rename_profile(
    profile_id: str,
    body: RenameProfile,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    res = await db.execute(
        select(VoiceProfile).where(VoiceProfile.id == profile_id, VoiceProfile.user_id == current_user.id)
    )
    p = res.scalar_one_or_none()
    if not p:
        raise HTTPException(status_code=404, detail="Profile not found")
    name = (body.name or "").strip()
    if not name:
        raise HTTPException(status_code=400, detail="Name required")
    p.name = name
    await db.commit()
    await db.refresh(p)
    return _to_out(p)


class MergeProfile(BaseModel):
    into: str   # Target profile id (merge this profile into it)


@router.post("/{profile_id}/merge", summary="Merge profiles (same person recognized as two)")
async def merge_profile(
    profile_id: str,
    body: MergeProfile,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    if profile_id == body.into:
        raise HTTPException(status_code=400, detail="Cannot merge into itself")
    res = await db.execute(
        select(VoiceProfile).where(
            VoiceProfile.user_id == current_user.id,
            VoiceProfile.id.in_([profile_id, body.into]),
        )
    )
    found = {p.id: p for p in res.scalars().all()}
    src, dst = found.get(profile_id), found.get(body.into)
    if not src or not dst:
        raise HTTPException(status_code=404, detail="Profile not found")
    # Weighted average of embeddings
    ns, nd = src.sample_count or 1, dst.sample_count or 1
    if src.embedding and dst.embedding and len(src.embedding) == len(dst.embedding):
        dst.embedding = [(d * nd + s * ns) / (ns + nd) for d, s in zip(dst.embedding, src.embedding)]
    dst.sample_count = ns + nd
    # Keep the source sample if the target has none
    if (not dst.sample_path) and src.sample_path:
        dst.sample_path = src.sample_path
        src.sample_path = None   # Prevent it from being deleted with the source
    from sqlalchemy.orm.attributes import flag_modified
    flag_modified(dst, "embedding")
    # Delete the source (and any leftover sample audio)
    if src.sample_path and os.path.exists(src.sample_path):
        try:
            os.remove(src.sample_path)
        except OSError:
            pass
    await db.delete(src)
    await db.commit()
    await db.refresh(dst)
    return _to_out(dst)


@router.delete("/{profile_id}", summary="Delete a profile")
async def delete_profile(
    profile_id: str,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    res = await db.execute(
        select(VoiceProfile).where(VoiceProfile.id == profile_id, VoiceProfile.user_id == current_user.id)
    )
    prof = res.scalar_one_or_none()
    if not prof:
        raise HTTPException(status_code=404, detail="Profile not found")
    if prof.sample_path and os.path.exists(prof.sample_path):
        try:
            os.remove(prof.sample_path)
        except OSError:
            pass
    await db.delete(prof)
    await db.commit()
    return {"ok": True}
