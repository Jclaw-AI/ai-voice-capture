from pathlib import Path
from typing import Optional
import secrets

from pydantic_settings import BaseSettings, SettingsConfigDict


def _read_version() -> str:
    for p in (Path(__file__).resolve().parents[3] / "VERSION", Path("/app/VERSION")):
        if p.is_file():
            return p.read_text().strip()
    return "0.0.0"


class Settings(BaseSettings):
    model_config = SettingsConfigDict(env_file=".env", case_sensitive=True, extra="ignore")

    # App
    APP_NAME: str = "AI Voice Capture"
    APP_VERSION: str = _read_version()
    DEBUG: bool = False
    API_PREFIX: str = "/api/v1"

    # Security
    SECRET_KEY: str = ""  # empty = generate once and store under UPLOAD_DIR
    ACCESS_TOKEN_EXPIRE_MINUTES: int = 60 * 24 * 7  # 7 days
    DEVICE_TOKEN_EXPIRE_DAYS: int = 365             # long-lived tokens for external device adapters
    ALGORITHM: str = "HS256"
    # Allow self sign-up. The first registered user always becomes admin.
    ALLOW_REGISTRATION: bool = True

    # Database
    DATABASE_URL: str = "postgresql+asyncpg://voicecapture:voicecapture@postgres:5432/voicecapture"

    # Storage
    UPLOAD_DIR: str = "/data/recordings"
    MAX_UPLOAD_SIZE: int = 500 * 1024 * 1024  # 500MB

    # LLM (notes). OpenAI-compatible /chat/completions by default; APIRouter is the default endpoint.
    LLM_PROVIDER: str = "openai"   # openai (compatible) | anthropic
    LLM_BASE_URL: str = "https://apirouter.jp/v1"
    LLM_API_KEY: Optional[str] = None
    LLM_MODEL: str = "gpt-4o-mini"
    LLM_MAX_TOKENS: int = 4096
    # Language of the generated notes (ja / en / zh ...)
    NOTES_LANGUAGE: str = "ja"

    # ASR (speech-to-text). Any OpenAI-compatible /audio/transcriptions endpoint.
    # APIRouter does not list transcription models, so ASR has its own endpoint and key.
    ASR_BASE_URL: str = "https://api.openai.com/v1"
    ASR_API_KEY: Optional[str] = None
    ASR_MODEL: str = "whisper-1"
    ASR_LANGUAGE: str = "ja"

    # Embedding (used by "ask my recordings"). Falls back to the LLM endpoint and key.
    EMBED_PROVIDER: str = "openai"  # openai (compatible) | ollama
    EMBED_BASE_URL: Optional[str] = None
    EMBED_API_KEY: Optional[str] = None
    EMBED_MODEL: str = "text-embedding-3-small"

    # Speaker recognition (voiceprints)
    VOICEPRINT_ENABLED: bool = True
    VOICEPRINT_MODEL_PATH: str = "/models/campplus.onnx"
    VOICEPRINT_THRESHOLD: float = 0.55   # cosine similarity above this = same person
    VOICEPRINT_MARGIN: float = 0.06      # best match must beat the runner-up by this much
    VOICEPRINT_MAX_SECONDS: float = 60.0  # max audio seconds used for enrollment / matching

    # CORS
    CORS_ORIGINS: list[str] = ["*"]


def _ensure_secret_key(s: Settings) -> None:
    """Without SECRET_KEY, keep one generated key in the data volume so all workers and restarts agree."""
    if s.SECRET_KEY:
        return
    path = Path(s.UPLOAD_DIR) / ".secret_key"
    try:
        path.parent.mkdir(parents=True, exist_ok=True)
        try:
            with open(path, "x") as f:  # exclusive create: two workers starting together agree on one key
                f.write(secrets.token_urlsafe(48))
            path.chmod(0o600)
        except FileExistsError:
            pass
        s.SECRET_KEY = path.read_text().strip()
    except OSError:
        s.SECRET_KEY = secrets.token_urlsafe(48)


settings = Settings()
_ensure_secret_key(settings)
