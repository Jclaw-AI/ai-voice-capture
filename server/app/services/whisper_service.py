"""
ASR (speech-to-text) service.
Works with any OpenAI-compatible /audio/transcriptions endpoint (OpenAI, Groq, SiliconFlow, local, etc.).
"""
import httpx
import asyncio
from pathlib import Path
from app.services.ai_config import asr_config
import logging

logger = logging.getLogger(__name__)


class WhisperService:
    async def transcribe(self, audio_path: str, recording_id: str | None = None) -> dict:
        """Transcribe an audio file. Returns {text, language, duration, segments}."""
        path = Path(audio_path)
        if not path.exists():
            raise FileNotFoundError(f"Audio file not found: {audio_path}")

        file_size = path.stat().st_size
        logger.info(f"Transcribing: {path.name} ({file_size/1024:.1f}KB)")

        cfg = await asr_config()
        if not cfg["api_key"]:
            logger.warning("No ASR API key, using mock transcription")
            return self._mock_transcribe(audio_path)

        return await self._transcribe_openai(audio_path, cfg)

    async def _transcribe_openai(self, audio_path: str, cfg: dict) -> dict:
        """OpenAI-compatible transcription endpoint."""
        url = f"{cfg['base_url']}/audio/transcriptions"
        headers = {"Authorization": f"Bearer {cfg['api_key']}"}

        async with httpx.AsyncClient(timeout=300.0) as client:
            with open(audio_path, "rb") as f:
                files = {"file": (Path(audio_path).name, f, "audio/mpeg")}
                data = {
                    "model": cfg["model"],
                    "response_format": "verbose_json",
                }
                if cfg.get("language"):
                    data["language"] = cfg["language"]
                resp = await client.post(url, headers=headers, files=files, data=data)
                resp.raise_for_status()
                result = resp.json()

        return {
            "text": result.get("text", ""),
            "language": result.get("language", cfg.get("language")),
            "duration": result.get("duration", 0),
            "segments": result.get("segments", []),
        }

    def _mock_transcribe(self, audio_path: str) -> dict:
        """Placeholder transcript used when no ASR API key is configured."""
        filename = Path(audio_path).stem
        return {
            "text": f"[Mock transcript for {filename}] これはサンプルの文字起こしです。ASR_API_KEY を設定すると実際の音声が文字起こしされます。来週の月曜までに見積もりを送ります。",
            "language": "ja",
            "duration": 60.0,
            "segments": [],
        }


whisper_service = WhisperService()
