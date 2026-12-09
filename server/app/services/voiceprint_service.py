"""
Voiceprint service (speaker embeddings).
- Model: 3D-Speaker CAM++ (multilingual zh+en), CPU inference via sherpa-onnx.
- Audio: ffmpeg decodes to 16kHz mono float32; per-speaker segments are concatenated before embedding.
- Enroll: when a speaker is named, their embedding is incrementally averaged into a VoiceProfile.
- Recognize: embed each speaker in a new recording and match against the user's profiles by cosine similarity.
"""
import asyncio
import logging
import subprocess

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm.attributes import flag_modified

from app.core.config import settings
from app.models.voice_profile import VoiceProfile

logger = logging.getLogger(__name__)


class VoiceprintService:
    def __init__(self):
        self._extractor = None
        self._np = None

    # ---- Model / dependencies (lazy-loaded; on failure the feature is disabled without affecting transcription) ----
    def _ready(self) -> bool:
        if not settings.VOICEPRINT_ENABLED:
            return False
        if self._extractor is not None:
            return True
        try:
            import numpy as np
            import sherpa_onnx
            cfg = sherpa_onnx.SpeakerEmbeddingExtractorConfig(
                model=settings.VOICEPRINT_MODEL_PATH, num_threads=2, provider="cpu"
            )
            self._extractor = sherpa_onnx.SpeakerEmbeddingExtractor(cfg)
            self._np = np
            logger.info(f"voiceprint model loaded, dim={self._extractor.dim}")
            return True
        except Exception as e:
            logger.warning(f"voiceprint unavailable: {e}")
            self._extractor = None
            return False

    # ---- Audio ----
    def _decode(self, path: str):
        """Decode any audio to 16kHz mono float32 numpy via ffmpeg."""
        np = self._np
        try:
            p = subprocess.run(
                ["ffmpeg", "-v", "quiet", "-i", path, "-ar", "16000", "-ac", "1", "-f", "f32le", "-"],
                capture_output=True, timeout=120,
            )
            if p.returncode != 0 or not p.stdout:
                return None
            return np.frombuffer(p.stdout, dtype=np.float32)
        except Exception as e:
            logger.warning(f"decode failed: {e}")
            return None

    def _embed(self, samples):
        """Embed a float32 waveform; returns list[float] or None."""
        if samples is None or len(samples) < 16000 * 1:  # < 1s is unreliable
            return None
        s = self._extractor.create_stream()
        s.accept_waveform(sample_rate=16000, waveform=samples)
        s.input_finished()
        if not self._extractor.is_ready(s):
            return None
        emb = self._extractor.compute(s)
        return [float(x) for x in emb]

    def _gather(self, audio, seg_list):
        """Concatenate [{start,end}] segments, truncated to MAX_SECONDS."""
        np = self._np
        sr = 16000
        max_n = int(settings.VOICEPRINT_MAX_SECONDS * sr)
        chunks, total = [], 0
        for seg in seg_list or []:
            a = int(float(seg.get("start", 0)) * sr)
            b = int(float(seg.get("end", 0)) * sr)
            if b <= a:
                continue
            chunk = audio[a:b]
            chunks.append(chunk)
            total += len(chunk)
            if total >= max_n:
                break
        if not chunks:
            return None
        out = np.concatenate(chunks)
        return out[:max_n] if len(out) > max_n else out

    @staticmethod
    def _cos(a, b) -> float:
        import numpy as np
        a = np.asarray(a, dtype=np.float32)
        b = np.asarray(b, dtype=np.float32)
        na, nb = np.linalg.norm(a), np.linalg.norm(b)
        if na == 0 or nb == 0:
            return 0.0
        return float(np.dot(a, b) / (na * nb))

    # ---- Enrollment ----
    async def enroll_from_recording(self, db: AsyncSession, recording, labels: dict):
        """Create/update profiles for named speakers (CPU work runs in a thread pool, off the event loop)."""
        if not labels or not self._ready():
            return
        seg_map = recording.speaker_segments or {}
        if not seg_map:
            return
        audio = await asyncio.to_thread(self._decode, recording.file_path)
        if audio is None:
            return
        for num, name in labels.items():
            name = (name or "").strip()
            if not name or str(num) not in seg_map:
                continue
            gathered = await asyncio.to_thread(lambda n=num: self._gather(audio, seg_map.get(str(n))))
            emb = await asyncio.to_thread(lambda: self._embed(gathered))
            if emb is None:
                continue
            prof = await self._upsert_profile(db, recording.user_id, name, emb)
            # Save/update a sample clip (up to ~6s of this speaker, for the user to review)
            if prof is not None and (not prof.sample_path):
                path = await asyncio.to_thread(lambda: self._save_sample(recording.user_id, prof.id, gathered))
                if path:
                    prof.sample_path = path
        await db.commit()

    def _save_sample(self, user_id: str, profile_id: str, samples) -> str | None:
        """Save a float32 waveform as a wav sample (max 6 seconds)."""
        if samples is None or len(samples) == 0:
            return None
        import os, wave, struct
        np = self._np
        sr = 16000
        clip = samples[: 6 * sr]
        pcm = (np.clip(clip, -1.0, 1.0) * 32767).astype(np.int16)
        d = os.path.join(settings.UPLOAD_DIR, "voiceprint_samples", user_id)
        os.makedirs(d, exist_ok=True)
        path = os.path.join(d, f"{profile_id}.wav")
        try:
            with wave.open(path, "wb") as w:
                w.setnchannels(1); w.setsampwidth(2); w.setframerate(sr)
                w.writeframes(pcm.tobytes())
            return path
        except Exception as e:
            logger.warning(f"save sample failed: {e}")
            return None

    async def _upsert_profile(self, db: AsyncSession, user_id: str, name: str, emb: list):
        res = await db.execute(
            select(VoiceProfile).where(VoiceProfile.user_id == user_id, VoiceProfile.name == name)
        )
        prof = res.scalar_one_or_none()
        if prof is None:
            prof = VoiceProfile(user_id=user_id, name=name, embedding=emb, sample_count=1)
            db.add(prof)
            await db.flush()   # Get prof.id so the sample can be saved
            return prof
        # Incremental average: new = (old*n + emb) / (n+1)
        np = self._np
        n = prof.sample_count or 1
        old = np.asarray(prof.embedding, dtype=np.float32)
        merged = (old * n + np.asarray(emb, dtype=np.float32)) / (n + 1)
        prof.embedding = [float(x) for x in merged]
        prof.sample_count = n + 1
        flag_modified(prof, "embedding")
        return prof

    # ---- Recognition ----
    async def recognize(self, db: AsyncSession, recording) -> dict:
        """Match each unnamed speaker in a recording; returns new labels as {num: name}."""
        if not self._ready():
            return {}
        seg_map = recording.speaker_segments or {}
        if not seg_map:
            return {}
        res = await db.execute(select(VoiceProfile).where(VoiceProfile.user_id == recording.user_id))
        profiles = res.scalars().all()
        if not profiles:
            return {}

        audio = await asyncio.to_thread(self._decode, recording.file_path)
        if audio is None:
            return {}

        existing = dict(recording.speaker_labels or {})
        result = {}
        for num, segs in seg_map.items():
            if existing.get(str(num)):   # Skip already named
                continue
            emb = await asyncio.to_thread(lambda s=segs: self._embed(self._gather(audio, s)))
            if emb is None:
                continue
            # Sort by similarity; take the best and second best
            ranked = sorted(((self._cos(emb, p.embedding), p.name) for p in profiles), reverse=True)
            best_sim, best_name = ranked[0]
            second_sim = ranked[1][0] if len(ranked) > 1 else 0.0
            # Require a close match that clearly beats the runner-up (otherwise ambiguous; don't guess)
            if best_sim >= settings.VOICEPRINT_THRESHOLD and (best_sim - second_sim) >= settings.VOICEPRINT_MARGIN:
                result[str(num)] = best_name
        return result


voiceprint_service = VoiceprintService()
