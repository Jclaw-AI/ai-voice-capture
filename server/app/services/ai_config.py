"""
Resolves the three AI channels: ASR (speech-to-text), LLM (notes) and Embedding (search).
Each channel has its own endpoint, API key and model, all OpenAI-compatible by default.
Priority: admin panel (DB) > environment variables > defaults.
"""
from app.core.config import settings
from app.services.settings_service import settings_service


async def _get(key: str, default: str | None = None) -> str | None:
    value = await settings_service.get(key, default)
    return value if value not in (None, "") else default


async def asr_config() -> dict:
    """Speech-to-text via an OpenAI-compatible /audio/transcriptions endpoint."""
    return {
        "provider": "openai",
        "base_url": (await _get("ASR_BASE_URL", settings.ASR_BASE_URL)).rstrip("/"),
        "api_key": await _get("ASR_API_KEY", settings.ASR_API_KEY),
        "model": await _get("ASR_MODEL", settings.ASR_MODEL),
        "language": await _get("ASR_LANGUAGE", settings.ASR_LANGUAGE),
    }


async def llm_config() -> dict:
    """Notes LLM: OpenAI-compatible /chat/completions (default) or Anthropic Messages API."""
    provider = (await _get("LLM_PROVIDER", settings.LLM_PROVIDER)) or "openai"
    return {
        "provider": provider,
        "base_url": (await _get("LLM_BASE_URL", settings.LLM_BASE_URL)).rstrip("/"),
        "api_key": await _get("LLM_API_KEY", settings.LLM_API_KEY),
        "model": await _get("LLM_MODEL", settings.LLM_MODEL),
        "max_tokens": settings.LLM_MAX_TOKENS,
    }


async def embedding_config() -> dict:
    """Embeddings: OpenAI-compatible /embeddings or Ollama /api/embed. Defaults to the LLM endpoint."""
    provider = (await _get("EMBED_PROVIDER", settings.EMBED_PROVIDER)) or "openai"
    llm = await llm_config()
    default_base = settings.EMBED_BASE_URL or (llm["base_url"] if llm["provider"] == "openai" else "https://api.openai.com/v1")
    return {
        "provider": provider,
        "base_url": (await _get("EMBED_BASE_URL", default_base)).rstrip("/"),
        "api_key": await _get("EMBED_API_KEY", settings.EMBED_API_KEY or llm["api_key"]),
        "model": await _get("EMBED_MODEL", settings.EMBED_MODEL),
    }


def ollama_root(base_url: str) -> str:
    """Root URL for Ollama's native API; accepts values ending in /v1 or /api."""
    root = base_url.rstrip("/")
    for suffix in ("/v1", "/api"):
        if root.endswith(suffix):
            root = root[: -len(suffix)].rstrip("/")
    return root
