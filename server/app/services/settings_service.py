"""
Runtime settings service: reads admin-editable settings (e.g. AI API keys) from the database,
with an in-memory cache so each analysis does not hit the DB; the cache is refreshed on write.
Precedence: DB setting > environment variable (settings).
"""
import time
import logging
from typing import Optional
from sqlalchemy import select
from app.core.database import AsyncSessionLocal
from app.models.setting import Setting

logger = logging.getLogger(__name__)

# Cache TTL in seconds. With multiple workers, after one worker writes,
# the others see the new value within CACHE_TTL seconds.
CACHE_TTL = 5.0

# Keys that can be managed (three AI channels)
MANAGED_KEYS = [
    # ASR (speech recognition)
    "ASR_PROVIDER", "ASR_BASE_URL", "ASR_API_KEY", "ASR_MODEL", "ASR_LANGUAGE",
    # LLM (text processing)
    "LLM_PROVIDER", "LLM_BASE_URL", "LLM_API_KEY", "LLM_MODEL",
    # Embeddings (vector search)
    "EMBED_PROVIDER", "EMBED_BASE_URL", "EMBED_API_KEY", "EMBED_MODEL",
]


class SettingsService:
    def __init__(self):
        self._cache: dict[str, Optional[str]] = {}
        self._cache_time: float = 0.0

    async def _ensure_loaded(self):
        # Reload when expired so workers are eventually consistent
        if (time.monotonic() - self._cache_time) < CACHE_TTL and self._cache_time > 0:
            return
        await self.reload()

    async def reload(self):
        async with AsyncSessionLocal() as db:
            result = await db.execute(select(Setting))
            rows = result.scalars().all()
            self._cache = {row.key: row.value for row in rows}
            self._cache_time = time.monotonic()

    async def get(self, key: str, default: Optional[str] = None) -> Optional[str]:
        await self._ensure_loaded()
        val = self._cache.get(key)
        if val is not None and val != "":
            return val
        return default

    async def get_all(self) -> dict[str, Optional[str]]:
        await self._ensure_loaded()
        return dict(self._cache)

    async def set_many(self, values: dict[str, Optional[str]]):
        """Update several settings (MANAGED_KEYS only); an empty string clears the value."""
        async with AsyncSessionLocal() as db:
            for key, value in values.items():
                if key not in MANAGED_KEYS:
                    continue
                result = await db.execute(select(Setting).where(Setting.key == key))
                row = result.scalar_one_or_none()
                if row:
                    row.value = value
                else:
                    db.add(Setting(key=key, value=value))
            await db.commit()
        await self.reload()
        logger.info(f"Settings updated: {list(values.keys())}")


settings_service = SettingsService()
