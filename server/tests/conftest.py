"""
Test setup: SQLite instead of Postgres, a temp upload dir, and the fake
OpenAI-compatible server (tests/fake_ai.py) for ASR, LLM and embeddings.
Environment must be set before the app is imported.
"""
import os
import socket
import sys
import tempfile
import threading
import time
from pathlib import Path

import pytest

TMP = Path(tempfile.mkdtemp(prefix="voicecapture-test-"))


def _free_port() -> int:
    with socket.socket() as s:
        s.bind(("127.0.0.1", 0))
        return s.getsockname()[1]


FAKE_PORT = _free_port()
FAKE_URL = f"http://127.0.0.1:{FAKE_PORT}/v1"

os.environ.update({
    "DATABASE_URL": f"sqlite+aiosqlite:///{TMP / 'test.db'}",
    "UPLOAD_DIR": str(TMP / "recordings"),
    "SECRET_KEY": "test-secret",
    "ASR_BASE_URL": FAKE_URL,
    "ASR_API_KEY": "test",
    "LLM_PROVIDER": "openai",
    "LLM_BASE_URL": FAKE_URL,
    "LLM_API_KEY": "test",
    "LLM_MODEL": "fake-model",
    "VOICEPRINT_ENABLED": "false",
})

sys.path.insert(0, str(Path(__file__).resolve().parent))  # fake_ai
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))  # app


@pytest.fixture(scope="session", autouse=True)
def fake_ai_server():
    import uvicorn
    import fake_ai

    server = uvicorn.Server(uvicorn.Config(fake_ai.app, host="127.0.0.1", port=FAKE_PORT, log_level="warning"))
    thread = threading.Thread(target=server.run, daemon=True)
    thread.start()
    for _ in range(100):
        if server.started:
            break
        time.sleep(0.05)
    yield
    server.should_exit = True
    thread.join(timeout=5)


@pytest.fixture(scope="session")
def client(fake_ai_server):
    from fastapi.testclient import TestClient
    from app.main import app

    with TestClient(app) as c:
        yield c


def wav_bytes(seconds: float = 0.5) -> bytes:
    """A tiny silent 16 kHz mono WAV file."""
    import struct
    rate = 16000
    data = b"\x00\x00" * int(rate * seconds)
    header = b"RIFF" + struct.pack("<I", 36 + len(data)) + b"WAVE"
    header += b"fmt " + struct.pack("<IHHIIHH", 16, 1, 1, rate, rate * 2, 2, 16)
    header += b"data" + struct.pack("<I", len(data))
    return header + data


def register(client, email: str, username: str, password: str = "password123") -> dict:
    r = client.post("/api/v1/auth/register", json={"email": email, "username": username, "password": password})
    assert r.status_code == 200, r.text
    return r.json()
