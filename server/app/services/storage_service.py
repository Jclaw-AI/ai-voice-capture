"""
File storage service: save, read and delete recording files.
"""
import os
import shutil
import aiofiles
from pathlib import Path
from fastapi import UploadFile
from app.core.config import settings
import logging
import uuid

logger = logging.getLogger(__name__)


class StorageService:
    def __init__(self):
        self.upload_dir = Path(settings.UPLOAD_DIR)
        self.upload_dir.mkdir(parents=True, exist_ok=True)

    def get_user_dir(self, user_id: str) -> Path:
        user_dir = self.upload_dir / user_id
        user_dir.mkdir(parents=True, exist_ok=True)
        return user_dir

    async def save_upload(self, file: UploadFile, user_id: str) -> dict:
        """Save an uploaded audio file."""
        user_dir = self.get_user_dir(user_id)
        file_id = str(uuid.uuid4())
        suffix = Path(file.filename).suffix or ".bin"
        filename = f"{file_id}{suffix}"
        file_path = user_dir / filename

        total_size = 0
        async with aiofiles.open(file_path, "wb") as out_file:
            while chunk := await file.read(1024 * 1024):  # 1MB chunks
                total_size += len(chunk)
                if total_size > settings.MAX_UPLOAD_SIZE:
                    await out_file.close()
                    file_path.unlink(missing_ok=True)
                    raise ValueError(f"File too large: max {settings.MAX_UPLOAD_SIZE/1024/1024:.0f}MB")
                await out_file.write(chunk)

        logger.info(f"Saved {filename} ({total_size/1024:.1f}KB) for user {user_id}")
        return {
            "file_name": file.filename or filename,
            "file_path": str(file_path),
            "file_size": total_size,
            "format": suffix.lstrip(".").lower(),
        }

    async def save_bytes(self, data: bytes, user_id: str, filename: str) -> dict:
        """Save raw bytes as a file."""
        user_dir = self.get_user_dir(user_id)
        file_path = user_dir / filename

        async with aiofiles.open(file_path, "wb") as f:
            await f.write(data)

        suffix = Path(filename).suffix.lstrip(".").lower()
        return {
            "file_name": filename,
            "file_path": str(file_path),
            "file_size": len(data),
            "format": suffix or "bin",
        }

    def delete_file(self, file_path: str) -> bool:
        try:
            Path(file_path).unlink(missing_ok=True)
            return True
        except Exception as e:
            logger.error(f"Failed to delete {file_path}: {e}")
            return False

    def get_file_path(self, file_path: str) -> Path:
        path = Path(file_path)
        if not path.exists():
            raise FileNotFoundError(f"File not found: {file_path}")
        return path

    def get_storage_stats(self, user_id: str) -> dict:
        user_dir = self.get_user_dir(user_id)
        total_size = sum(f.stat().st_size for f in user_dir.rglob("*") if f.is_file())
        file_count = sum(1 for f in user_dir.rglob("*") if f.is_file())
        return {"total_size": total_size, "file_count": file_count}


storage_service = StorageService()
