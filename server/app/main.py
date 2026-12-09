from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from contextlib import asynccontextmanager
import logging
import os

from app.core.config import settings
from app.core.database import init_db, startup_lock
import app.models  # noqa: F401  register every table on Base.metadata
from app.routers import auth, recordings, analysis, devices, ingest, admin, insights, legal, voiceprints, glossary

logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s [%(levelname)s] %(name)s: %(message)s",
)
logger = logging.getLogger(__name__)


@asynccontextmanager
async def lifespan(app: FastAPI):
    logger.info(f"Starting {settings.APP_NAME} v{settings.APP_VERSION}")
    # Create upload directory
    os.makedirs(settings.UPLOAD_DIR, exist_ok=True)
    # Create tables and seed default legal documents, one worker at a time
    from app.routers.legal import seed_legal_docs
    async with startup_lock():
        await init_db()
        await seed_legal_docs()
    logger.info("Database initialized")
    yield
    logger.info("Shutting down")


app = FastAPI(
    title=f"{settings.APP_NAME} API",
    description="""
Backend for AI Voice Capture: recording -> transcription -> AI notes (summary, key points, to-dos).

**Recording sources**
- Phone microphone and file import: `POST /api/v1/recordings/upload`
- External devices: `POST /api/v1/ingest` with a token from `POST /api/v1/auth/device-token`

AI endpoints are configurable (OpenAI-compatible; APIRouter by default for the LLM).
    """,
    version=settings.APP_VERSION,
    lifespan=lifespan,
    docs_url="/docs",
    redoc_url="/redoc",
)

# CORS
app.add_middleware(
    CORSMiddleware,
    allow_origins=settings.CORS_ORIGINS,
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

# Routers
api_prefix = settings.API_PREFIX
app.include_router(auth.router, prefix=api_prefix)
app.include_router(recordings.router, prefix=api_prefix)
app.include_router(analysis.router, prefix=api_prefix)
app.include_router(devices.router, prefix=api_prefix)
app.include_router(ingest.router, prefix=api_prefix)
app.include_router(admin.router, prefix=api_prefix)
app.include_router(insights.router, prefix=api_prefix)
app.include_router(legal.router, prefix=api_prefix)
app.include_router(voiceprints.router, prefix=api_prefix)
app.include_router(glossary.router, prefix=api_prefix)


@app.get("/", tags=["Health"])
async def root():
    return {
        "app": settings.APP_NAME,
        "version": settings.APP_VERSION,
        "status": "running",
        "docs": "/docs",
    }


@app.get("/health", tags=["Health"])
async def health():
    return {"status": "ok"}
