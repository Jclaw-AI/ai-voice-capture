from contextlib import asynccontextmanager
from sqlalchemy.ext.asyncio import create_async_engine, AsyncSession, async_sessionmaker
from sqlalchemy.orm import DeclarativeBase
from app.core.config import settings


_pool_args = {} if settings.DATABASE_URL.startswith("sqlite") else {"pool_size": 10, "max_overflow": 20}
engine = create_async_engine(
    settings.DATABASE_URL,
    echo=settings.DEBUG,
    pool_pre_ping=True,
    **_pool_args,
)

AsyncSessionLocal = async_sessionmaker(
    engine,
    class_=AsyncSession,
    expire_on_commit=False,
)


class Base(DeclarativeBase):
    pass


async def get_db():
    async with AsyncSessionLocal() as session:
        try:
            yield session
            await session.commit()
        except Exception:
            await session.rollback()
            raise
        finally:
            await session.close()


@asynccontextmanager
async def startup_lock():
    """Serialize startup (table creation, seeding) across uvicorn workers with a Postgres advisory lock."""
    if engine.dialect.name != "postgresql":
        yield
        return
    from sqlalchemy import text
    async with engine.connect() as conn:
        await conn.execute(text("SELECT pg_advisory_lock(72400101)"))
        await conn.commit()
        try:
            yield
        finally:
            await conn.execute(text("SELECT pg_advisory_unlock(72400101)"))
            await conn.commit()


async def init_db():
    async with engine.begin() as conn:
        await conn.run_sync(Base.metadata.create_all)
        # Lightweight migration: create_all does not add columns to existing tables, so add them idempotently.
        await _migrate(conn)


# Columns added to existing tables (Postgres supports ADD COLUMN IF NOT EXISTS).
_MIGRATIONS = [
    "ALTER TABLE recordings ADD COLUMN IF NOT EXISTS speaker_labels JSON DEFAULT '{}'::json",
    "ALTER TABLE recordings ADD COLUMN IF NOT EXISTS speaker_segments JSON DEFAULT '{}'::json",
    "ALTER TABLE recordings ADD COLUMN IF NOT EXISTS auto_speakers JSON DEFAULT '[]'::json",
    "ALTER TABLE analyses ADD COLUMN IF NOT EXISTS insight TEXT",
    "ALTER TABLE voice_profiles ADD COLUMN IF NOT EXISTS sample_path VARCHAR",
    "ALTER TABLE recordings ADD COLUMN IF NOT EXISTS transcript_sentences JSON DEFAULT '[]'::json",
    "ALTER TABLE analyses ADD COLUMN IF NOT EXISTS commitments JSON DEFAULT '[]'::json",
]


async def _migrate(conn):
    from sqlalchemy import text
    for stmt in _MIGRATIONS:
        try:
            await conn.execute(text(stmt))
        except Exception:
            pass
