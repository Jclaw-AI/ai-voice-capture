# Build context is the repository root (see docker-compose.yml).
FROM python:3.13-slim

WORKDIR /app

# ffmpeg decodes audio for speaker recognition; curl is used by the health check.
RUN apt-get update && apt-get install -y --no-install-recommends \
    ffmpeg \
    curl \
    && rm -rf /var/lib/apt/lists/*

COPY server/requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

# Speaker embedding model: 3D-Speaker CAM++ (Apache-2.0), 27 MB, CPU only.
ARG VOICEPRINT_MODEL_URL=https://github.com/k2-fsa/sherpa-onnx/releases/download/speaker-recongition-models/3dspeaker_speech_campplus_sv_zh_en_16k-common_advanced.onnx
RUN mkdir -p /models && (curl -fsSL -o /models/campplus.onnx "$VOICEPRINT_MODEL_URL" \
    || echo "voiceprint model download failed; speaker recognition will be disabled")

COPY VERSION /app/VERSION
COPY server/app /app/app
# Fake OpenAI-compatible ASR/LLM used by the "demo" compose profile and tests.
COPY server/tests/fake_ai.py /app/tests/fake_ai.py

RUN mkdir -p /data/recordings
EXPOSE 8000

CMD ["uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8000", "--workers", "2"]
