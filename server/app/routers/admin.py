"""
Admin API for the admin console.
All endpoints require a user with is_admin=True.
"""
from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy import select, func, distinct
from typing import Optional
from pydantic import BaseModel

from app.core.database import get_db
from app.core.config import settings as app_settings
from app.middleware.auth import get_current_admin
from app.models.user import User
from app.models.recording import Recording
from app.models.analysis import Analysis
from app.models.device import Device
from app.services.settings_service import settings_service
from app.services.ai_config import asr_config, llm_config, embedding_config, ollama_root
from app.services.embedding_service import embedding_service

router = APIRouter(prefix="/admin", tags=["Admin"])


# ─── Schemas ────────────────────────────────────────────────────────────────

class StatsResponse(BaseModel):
    total_users: int
    total_recordings: int
    total_analyses: int
    storage_used_mb: float
    recordings_today: int
    active_users_7d: int
    status_breakdown: dict
    plan_breakdown: dict


class UserItem(BaseModel):
    id: str
    email: str
    username: str
    plan: str
    is_active: bool
    is_admin: bool
    ai_quota_used: int
    created_at: Optional[str]

    class Config:
        from_attributes = True


class UserListResponse(BaseModel):
    items: list[UserItem]
    total: int
    page: int
    per_page: int


class UpdateUserRequest(BaseModel):
    is_active: Optional[bool] = None
    plan: Optional[str] = None
    is_admin: Optional[bool] = None


# ─── Routes ─────────────────────────────────────────────────────────────────

@router.get("/stats", response_model=StatsResponse)
async def get_stats(
    db: AsyncSession = Depends(get_db),
    _: User = Depends(get_current_admin),
):
    """Dashboard stats."""
    from datetime import datetime, timedelta, timezone

    now = datetime.now(timezone.utc)
    today_start = now.replace(hour=0, minute=0, second=0, microsecond=0)
    seven_days_ago = now - timedelta(days=7)

    # Total counts
    total_users = (await db.execute(select(func.count(User.id)))).scalar_one()
    total_recordings = (await db.execute(
        select(func.count(Recording.id)).where(Recording.is_deleted == False)
    )).scalar_one()
    total_analyses = (await db.execute(select(func.count(Analysis.id)))).scalar_one()

    # Storage (sum of file sizes in bytes → MB)
    storage_bytes = (await db.execute(
        select(func.coalesce(func.sum(Recording.file_size), 0))
        .where(Recording.is_deleted == False)
    )).scalar_one()
    storage_used_mb = round(storage_bytes / (1024 * 1024), 2)

    # Recordings today
    recordings_today = (await db.execute(
        select(func.count(Recording.id))
        .where(Recording.created_at >= today_start)
        .where(Recording.is_deleted == False)
    )).scalar_one()

    # Active users in last 7 days (users who have recordings)
    active_users_7d = (await db.execute(
        select(func.count(distinct(Recording.user_id)))
        .where(Recording.created_at >= seven_days_ago)
    )).scalar_one()

    # Status breakdown
    statuses = ["uploaded", "transcribing", "transcribed", "analyzing", "done", "error"]
    status_breakdown = {}
    for s in statuses:
        count = (await db.execute(
            select(func.count(Recording.id))
            .where(Recording.status == s)
            .where(Recording.is_deleted == False)
        )).scalar_one()
        status_breakdown[s] = count

    # Plan breakdown
    plans = ["free", "pro", "enterprise"]
    plan_breakdown = {}
    for p in plans:
        count = (await db.execute(
            select(func.count(User.id)).where(User.plan == p)
        )).scalar_one()
        plan_breakdown[p] = count

    return StatsResponse(
        total_users=total_users,
        total_recordings=total_recordings,
        total_analyses=total_analyses,
        storage_used_mb=storage_used_mb,
        recordings_today=recordings_today,
        active_users_7d=active_users_7d,
        status_breakdown=status_breakdown,
        plan_breakdown=plan_breakdown,
    )


@router.get("/analysis-stats", summary="AI analysis stats (global)")
async def admin_analysis_stats(
    db: AsyncSession = Depends(get_db),
    _: User = Depends(get_current_admin),
):
    """For the admin Analysis page: total analyses, average sentiment and top tags (global)."""
    result = await db.execute(select(Analysis).where(Analysis.status == "done"))
    analyses = result.scalars().all()

    total = len(analyses)

    # Average sentiment: positive=1 / neutral=0 / negative=-1
    smap = {"positive": 1.0, "neutral": 0.0, "negative": -1.0}
    scores = [smap[a.sentiment] for a in analyses if a.sentiment in smap]
    avg_sentiment = round(sum(scores) / len(scores), 2) if scores else None

    # Top tags
    counts: dict[str, int] = {}
    for a in analyses:
        for tag in (a.tags or []):
            if isinstance(tag, str) and tag.strip():
                counts[tag] = counts.get(tag, 0) + 1
    top_tags = [
        {"tag": k, "count": v}
        for k, v in sorted(counts.items(), key=lambda kv: kv[1], reverse=True)[:30]
    ]

    return {
        "total_analyses": total,
        "avg_sentiment": avg_sentiment,
        "top_tags": top_tags,
    }


@router.get("/users", response_model=UserListResponse)
async def list_users(
    page: int = Query(1, ge=1),
    per_page: int = Query(20, ge=1, le=100),
    search: Optional[str] = Query(None),
    db: AsyncSession = Depends(get_db),
    _: User = Depends(get_current_admin),
):
    """List users (paginated, searchable)."""
    query = select(User)
    count_query = select(func.count(User.id))

    if search:
        like_str = f"%{search}%"
        from sqlalchemy import or_
        query = query.where(or_(
            User.username.ilike(like_str),
            User.email.ilike(like_str),
        ))
        count_query = count_query.where(or_(
            User.username.ilike(like_str),
            User.email.ilike(like_str),
        ))

    total = (await db.execute(count_query)).scalar_one()

    query = query.order_by(User.created_at.desc())
    query = query.offset((page - 1) * per_page).limit(per_page)
    result = await db.execute(query)
    users = result.scalars().all()

    items = [
        UserItem(
            id=u.id,
            email=u.email,
            username=u.username,
            plan=u.plan,
            is_active=u.is_active,
            is_admin=u.is_admin,
            ai_quota_used=u.ai_quota_used,
            created_at=u.created_at.isoformat() if u.created_at else None,
        )
        for u in users
    ]

    return UserListResponse(items=items, total=total, page=page, per_page=per_page)


@router.patch("/users/{user_id}")
async def update_user(
    user_id: str,
    body: UpdateUserRequest,
    db: AsyncSession = Depends(get_db),
    current_admin: User = Depends(get_current_admin),
):
    """Update a user (plan / status / admin flag)."""
    result = await db.execute(select(User).where(User.id == user_id))
    user = result.scalar_one_or_none()
    if not user:
        raise HTTPException(status_code=404, detail="User not found")

    if body.is_active is not None:
        user.is_active = body.is_active
    if body.plan is not None:
        if body.plan not in ("free", "pro", "enterprise"):
            raise HTTPException(status_code=400, detail="Invalid plan")
        user.plan = body.plan
    if body.is_admin is not None:
        # Admins cannot revoke their own admin flag
        if user.id == current_admin.id and not body.is_admin:
            raise HTTPException(status_code=400, detail="Cannot revoke your own admin")
        user.is_admin = body.is_admin

    await db.commit()
    return {"ok": True, "user_id": user_id}


class RelabelSourceRequest(BaseModel):
    user_email: str
    from_source: str   # e.g. "manual"
    to_source: str     # e.g. "device"


@router.post("/recordings/relabel-source", summary="Bulk-relabel recording source (maintenance)")
async def relabel_source(
    body: RelabelSourceRequest,
    db: AsyncSession = Depends(get_db),
    _: User = Depends(get_current_admin),
):
    """Change the source of a user's recordings from one value to another (fixes old unlabeled data)."""
    if body.to_source not in ("device", "app", "import"):
        raise HTTPException(status_code=400, detail="Invalid to_source")
    u = (await db.execute(select(User).where(User.email == body.user_email))).scalar_one_or_none()
    if not u:
        raise HTTPException(status_code=404, detail="User not found")
    from sqlalchemy import update as sa_update
    res = await db.execute(
        sa_update(Recording)
        .where(Recording.user_id == u.id, Recording.sync_source == body.from_source)
        .values(sync_source=body.to_source)
    )
    await db.commit()
    return {"ok": True, "updated": res.rowcount}


@router.get("/users/{user_id}/voiceprints", summary="List a user's voiceprint profiles (admin)")
async def user_voiceprints(
    user_id: str,
    db: AsyncSession = Depends(get_db),
    _: User = Depends(get_current_admin),
):
    import os
    from app.models.voice_profile import VoiceProfile
    res = await db.execute(
        select(VoiceProfile).where(VoiceProfile.user_id == user_id).order_by(VoiceProfile.name)
    )
    items = [{"id": p.id, "name": p.name, "sample_count": p.sample_count or 0,
              "has_sample": bool(p.sample_path and os.path.exists(p.sample_path))}
             for p in res.scalars().all()]
    return {"items": items}


@router.get("/voiceprints/{profile_id}/sample", summary="Play a profile's sample audio (admin)")
async def admin_voiceprint_sample(
    profile_id: str,
    db: AsyncSession = Depends(get_db),
    _: User = Depends(get_current_admin),
):
    import os
    from fastapi.responses import FileResponse
    from app.models.voice_profile import VoiceProfile
    p = (await db.execute(select(VoiceProfile).where(VoiceProfile.id == profile_id))).scalar_one_or_none()
    if not p or not p.sample_path or not os.path.exists(p.sample_path):
        raise HTTPException(status_code=404, detail="No sample")
    return FileResponse(p.sample_path, media_type="audio/wav", filename=f"{p.name}.wav")


# ─── AI service settings ───────────────────────────────────────────────────────────

# Secret settings that must be masked
SECRET_KEYS = {"ANTHROPIC_API_KEY", "OPENAI_API_KEY"}


class SettingsUpdate(BaseModel):
    """Update AI channel settings. Only provided fields change; for keys, empty string clears and omitted keeps."""
    # ASR
    ASR_PROVIDER: Optional[str] = None
    ASR_BASE_URL: Optional[str] = None
    ASR_API_KEY: Optional[str] = None
    ASR_MODEL: Optional[str] = None
    ASR_LANGUAGE: Optional[str] = None
    # LLM
    LLM_PROVIDER: Optional[str] = None
    LLM_BASE_URL: Optional[str] = None
    LLM_API_KEY: Optional[str] = None
    LLM_MODEL: Optional[str] = None
    # Embeddings
    EMBED_PROVIDER: Optional[str] = None
    EMBED_BASE_URL: Optional[str] = None
    EMBED_API_KEY: Optional[str] = None
    EMBED_MODEL: Optional[str] = None


class TestRequest(BaseModel):
    channel: str  # asr | llm | embedding


def _mask(value: Optional[str]) -> str:
    if not value:
        return ""
    if len(value) <= 8:
        return "••••"
    return f"{value[:4]}••••{value[-4:]}"


@router.get("/settings", summary="Get AI channel settings (keys masked)")
async def get_settings(_: User = Depends(get_current_admin)):
    """
    Return ASR / LLM / Embedding settings. Keys are returned only as "is set" plus a masked preview, never in plain text.
    """
    asr = await asr_config()
    llm = await llm_config()
    emb = await embedding_config()
    db_values = await settings_service.get_all()

    def source(key: str) -> str:
        v = db_values.get(key)
        return "database" if (v is not None and v != "") else "env"

    def key_info(value: Optional[str], db_key: str) -> dict:
        return {"set": bool(value), "preview": _mask(value), "source": source(db_key)}

    return {
        "asr": {
            "provider": asr["provider"],
            "base_url": asr["base_url"],
            "model": asr["model"],
            "language": asr.get("language") or "",
            "api_key": key_info(asr["api_key"], "ASR_API_KEY"),
        },
        "llm": {
            "provider": llm["provider"],
            "base_url": llm["base_url"],
            "model": llm["model"],
            "api_key": key_info(llm["api_key"], "LLM_API_KEY"),
        },
        "embedding": {
            "provider": emb["provider"],
            "base_url": emb["base_url"],
            "model": emb["model"],
            "api_key": key_info(emb["api_key"], "EMBED_API_KEY"),
        },
    }


@router.put("/settings", summary="Update AI channel settings")
async def update_settings(
    body: SettingsUpdate,
    _: User = Depends(get_current_admin),
):
    updates: dict[str, str] = {}
    payload = body.model_dump(exclude_unset=True)
    for key, value in payload.items():
        if value is None:
            continue
        updates[key] = value.strip() if isinstance(value, str) else value

    if updates:
        await settings_service.set_many(updates)

    return {"ok": True, "updated": list(updates.keys())}


@router.post("/settings/test", summary="Test AI channel connectivity")
async def test_settings(body: TestRequest, _: User = Depends(get_current_admin)):
    """Make a minimal call to the given channel to check endpoint + key + model."""
    channel = body.channel.lower()
    try:
        if channel == "llm":
            return await _test_llm()
        elif channel == "embedding":
            return await _test_embedding()
        elif channel == "asr":
            return await _test_asr()
        else:
            raise HTTPException(status_code=400, detail="Unknown channel")
    except HTTPException:
        raise
    except Exception as e:
        return {"ok": False, "message": str(e)}


def _http_fail(url: str, resp) -> dict:
    """Expose the provider's status code and response body to help diagnose (e.g. "model not found")."""
    body = ""
    try:
        body = resp.text or ""
    except Exception:
        pass
    # Try to extract error.message from JSON
    try:
        j = resp.json()
        if isinstance(j, dict):
            err = j.get("error")
            if isinstance(err, dict) and err.get("message"):
                body = err["message"]
            elif isinstance(err, str):
                body = err
            elif j.get("message"):
                body = j["message"]
    except Exception:
        pass
    return {
        "ok": False,
        "message": f"HTTP {resp.status_code}：{body[:300] or url}",
    }


async def _test_llm() -> dict:
    cfg = await llm_config()
    if not cfg["api_key"]:
        return {"ok": False, "message": "LLM API key is not set"}
    if cfg["provider"] == "anthropic":
        import anthropic
        client = anthropic.Anthropic(api_key=cfg["api_key"], base_url=cfg["base_url"])
        msg = client.messages.create(
            model=cfg["model"], max_tokens=8,
            messages=[{"role": "user", "content": "ping"}],
        )
        text = msg.content[0].text if msg.content else ""
        return {"ok": True, "message": f"LLM connection OK ({cfg['model']})", "detail": text[:50]}
    else:
        import httpx
        url = f"{cfg['base_url']}/chat/completions"
        async with httpx.AsyncClient(timeout=30.0) as client:
            resp = await client.post(
                url,
                headers={"Authorization": f"Bearer {cfg['api_key']}"},
                json={"model": cfg["model"], "max_tokens": 8,
                      "messages": [{"role": "user", "content": "ping"}]},
            )
        if resp.status_code >= 400:
            return _http_fail(url, resp)
        try:
            content = resp.json()["choices"][0]["message"]["content"]
        except Exception:
            content = ""
        return {"ok": True, "message": f"LLM connection OK ({cfg['model']})", "detail": content[:50]}


async def _test_embedding() -> dict:
    cfg = await embedding_config()
    if not cfg["api_key"]:
        return {"ok": False, "message": "Embedding API key is not set"}
    import httpx
    headers = {"Authorization": f"Bearer {cfg['api_key']}"}
    async with httpx.AsyncClient(timeout=30.0) as client:
        if cfg["provider"] == "ollama":
            url = f"{ollama_root(cfg['base_url'])}/api/embed"
            resp = await client.post(url, headers=headers,
                                     json={"model": cfg["model"], "input": "connection test"})
            if resp.status_code >= 400:
                return _http_fail(url, resp)
            try:
                vec = resp.json()["embeddings"][0]
            except Exception:
                return {"ok": False, "message": "Unexpected response format: embeddings[0] not found"}
        else:
            url = f"{cfg['base_url']}/embeddings"
            resp = await client.post(url, headers=headers,
                                     json={"model": cfg["model"], "input": "connection test"})
            if resp.status_code >= 400:
                return _http_fail(url, resp)
            try:
                vec = resp.json()["data"][0]["embedding"]
            except Exception:
                return {"ok": False, "message": "Unexpected response format: data[0].embedding not found"}
    return {"ok": True, "message": f"Embedding connection OK ({cfg['model']})", "detail": f"Vector dimension {len(vec)}"}


def _tiny_wav() -> bytes:
    """Generate a 0.1s 16kHz mono silent WAV to probe whether the transcription endpoint works."""
    import struct
    sample_rate, num_samples = 16000, 1600
    data = b"\x00\x00" * num_samples
    header = b"RIFF" + struct.pack("<I", 36 + len(data)) + b"WAVE"
    header += b"fmt " + struct.pack("<IHHIIHH", 16, 1, 1, sample_rate, sample_rate * 2, 2, 16)
    header += b"data" + struct.pack("<I", len(data))
    return header + data


async def _test_asr() -> dict:
    """Actually call /audio/transcriptions to tell apart "no endpoint (404)", "bad key (401)" and "OK"."""
    cfg = await asr_config()
    if not cfg["api_key"]:
        return {"ok": False, "message": "ASR API key is not set"}
    import httpx
    url = f"{cfg['base_url']}/audio/transcriptions"
    files = {"file": ("test.wav", _tiny_wav(), "audio/wav")}
    data = {"model": cfg["model"]}
    async with httpx.AsyncClient(timeout=30.0) as client:
        resp = await client.post(
            url, headers={"Authorization": f"Bearer {cfg['api_key']}"},
            files=files, data=data,
        )
    code = resp.status_code
    if code < 300:
        return {"ok": True, "message": f"ASR connection OK ({cfg['model']})", "detail": cfg["base_url"]}
    if code in (400, 422):
        # Endpoint exists and auth passed; it only rejected the short test audio, so treat as OK
        return {"ok": True, "message": f"ASR endpoint available ({cfg['model']})",
                "detail": "Authenticated (the silent test clip was ignored by the server)"}
    if code == 404:
        return {"ok": False,
                "message": f"HTTP 404: this provider has no /audio/transcriptions endpoint and does not support OpenAI-compatible speech recognition. Use a provider that does (e.g. Groq / SiliconFlow)."}
    return _http_fail(url, resp)
