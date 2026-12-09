"""
AI processing pipeline: transcribe -> analyze -> store results.
"""
import asyncio
import logging
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy import select
from app.models.recording import Recording
from app.models.analysis import Analysis
from app.services.whisper_service import whisper_service
from app.services.ai_service import ai_service
from app.core.database import AsyncSessionLocal

logger = logging.getLogger(__name__)


class PipelineService:

    async def process_recording(self, recording_id: str):
        """Full pipeline: transcription + AI analysis."""
        async with AsyncSessionLocal() as db:
            try:
                # Get recording
                result = await db.execute(
                    select(Recording).where(Recording.id == recording_id)
                )
                recording = result.scalar_one_or_none()
                if not recording:
                    logger.error(f"Recording not found: {recording_id}")
                    return

                logger.info(f"Starting pipeline for recording: {recording_id}")

                # Step 1: Transcribe
                await self._update_recording_status(db, recording, "transcribing")
                try:
                    transcript_result = await whisper_service.transcribe(recording.file_path, recording_id=recording.id)
                    recording.transcript = transcript_result["text"]
                    recording.transcript_language = transcript_result.get("language")
                    # No speech / empty recording: finish cleanly, not an error, and skip the LLM analysis
                    if transcript_result.get("no_speech") or not (recording.transcript or "").strip():
                        recording.status = "no_speech"
                        if transcript_result.get("duration"):
                            recording.duration = transcript_result["duration"]
                        await db.commit()
                        logger.info(f"Recording {recording_id}: no speech detected, skip analysis")
                        return
                    if transcript_result.get("segments"):
                        recording.segments = transcript_result["segments"]
                    if transcript_result.get("sentences"):
                        recording.transcript_sentences = transcript_result["sentences"]
                    if transcript_result.get("speaker_segments"):
                        recording.speaker_segments = transcript_result["speaker_segments"]
                        # Voiceprint recognition: auto-label speakers that have a profile
                        try:
                            from app.services.voiceprint_service import voiceprint_service
                            from sqlalchemy.orm.attributes import flag_modified
                            auto = await voiceprint_service.recognize(db, recording)
                            if auto:
                                merged = dict(recording.speaker_labels or {})
                                merged.update(auto)
                                recording.speaker_labels = merged
                                # Mark as AI-guessed and unconfirmed; only learned after the user confirms or corrects
                                recording.auto_speakers = sorted(set(list(recording.auto_speakers or []) + list(auto.keys())))
                                flag_modified(recording, "speaker_labels")
                                flag_modified(recording, "auto_speakers")
                                logger.info(f"voiceprint auto-labeled (unconfirmed): {auto}")
                        except Exception as e:
                            logger.warning(f"voiceprint recognize skipped: {e}")
                    if transcript_result.get("duration"):
                        recording.duration = transcript_result["duration"]
                    # Apply the personal glossary (fix misrecognized words)
                    try:
                        from app.models.glossary import GlossaryTerm
                        terms = (await db.execute(
                            select(GlossaryTerm).where(GlossaryTerm.user_id == recording.user_id)
                        )).scalars().all()
                        if terms and recording.transcript:
                            t = recording.transcript
                            for g in terms:
                                if g.wrong:
                                    t = t.replace(g.wrong, g.right)
                            recording.transcript = t
                    except Exception as e:
                        logger.warning(f"glossary apply skipped: {e}")
                    recording.status = "transcribed"
                    await db.commit()
                    logger.info(f"Transcription done: {len(recording.transcript)} chars")
                except Exception as e:
                    logger.error(f"Transcription failed: {e}")
                    recording.status = "error"
                    await db.commit()
                    return

                # Step 2: AI Analysis
                await self._update_recording_status(db, recording, "analyzing")
                try:
                    ref = recording.recorded_at or recording.created_at
                    ref_str = ref.isoformat() if ref else None
                    analysis_data = await ai_service.analyze_transcript(
                        recording.transcript, recording_id,
                        scene=getattr(recording, "scene", "general") or "general",
                        reference_time=ref_str,
                    )

                    # Create or update analysis record
                    result = await db.execute(
                        select(Analysis).where(Analysis.recording_id == recording_id)
                    )
                    analysis = result.scalar_one_or_none()
                    if not analysis:
                        analysis = Analysis(recording_id=recording_id)
                        db.add(analysis)

                    analysis.insight = analysis_data.get("insight")
                    analysis.summary = analysis_data.get("summary")
                    analysis.key_points = analysis_data.get("key_points", [])
                    analysis.action_items = analysis_data.get("action_items", [])
                    analysis.tags = analysis_data.get("tags", [])
                    analysis.category = analysis_data.get("category")
                    analysis.people_mentioned = analysis_data.get("people_mentioned", [])
                    analysis.places_mentioned = analysis_data.get("places_mentioned", [])
                    analysis.key_numbers = analysis_data.get("key_numbers", [])
                    analysis.risks = analysis_data.get("risks", [])
                    analysis.reminders = analysis_data.get("reminders", [])
                    analysis.commitments = analysis_data.get("commitments", [])
                    analysis.sentiment = analysis_data.get("sentiment")
                    analysis.importance = analysis_data.get("importance", 3)
                    analysis.model_used = analysis_data.get("model_used")
                    analysis.tokens_used = analysis_data.get("tokens_used", 0)
                    analysis.analysis_duration = analysis_data.get("analysis_duration", 0)
                    analysis.status = analysis_data.get("status", "done")
                    analysis.error_message = analysis_data.get("error_message")

                    recording.status = "done"
                    await db.commit()
                    logger.info(f"Analysis done for recording: {recording_id}")

                except Exception as e:
                    logger.error(f"Analysis failed: {e}")
                    recording.status = "error"
                    await db.commit()

            except Exception as e:
                logger.error(f"Pipeline error for {recording_id}: {e}")
                await db.rollback()

    async def _update_recording_status(self, db: AsyncSession, recording: Recording, status: str):
        recording.status = status
        await db.commit()


pipeline_service = PipelineService()
