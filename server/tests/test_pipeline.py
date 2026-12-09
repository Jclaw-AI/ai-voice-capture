from conftest import register, wav_bytes


def auth(token: str) -> dict:
    return {"Authorization": f"Bearer {token}"}


def test_health(client):
    r = client.get("/health")
    assert r.status_code == 200
    assert r.json() == {"status": "ok"}


def test_first_user_is_admin(client):
    first = register(client, "owner@example.com", "owner")
    second = register(client, "member@example.com", "member")
    assert first["user"]["is_admin"] is True
    assert second["user"]["is_admin"] is False


def test_upload_transcribe_notes(client):
    token = register(client, "upload@example.com", "upload")["access_token"]
    r = client.post(
        "/api/v1/recordings/upload?scene=meeting&source=app",
        files={"file": ("memo.wav", wav_bytes(), "audio/wav")},
        headers=auth(token),
    )
    assert r.status_code == 200, r.text
    rec_id = r.json()["id"]

    # BackgroundTasks run before TestClient returns, so the pipeline is done.
    rec = client.get(f"/api/v1/recordings/{rec_id}", headers=auth(token)).json()
    assert rec["status"] == "done", rec
    assert "テスト計画" in rec["transcript"]
    assert rec["sync_source"] == "app"

    notes = client.get(f"/api/v1/analysis/recording/{rec_id}", headers=auth(token)).json()
    assert notes["summary"]
    assert notes["action_items"][0]["content"] == "テスト計画をまとめる"
    assert notes["model_used"] == "fake-model"


def test_rejects_non_audio(client):
    token = register(client, "bad@example.com", "bad")["access_token"]
    r = client.post(
        "/api/v1/recordings/upload",
        files={"file": ("notes.txt", b"hello", "text/plain")},
        headers=auth(token),
    )
    assert r.status_code == 400


def test_device_ingest_is_idempotent(client):
    token = register(client, "device@example.com", "device")["access_token"]
    device_token = client.post("/api/v1/auth/device-token?name=desk", headers=auth(token)).json()["access_token"]

    form = {"device_id": "desk-recorder-1", "device_name": "Desk recorder",
            "external_id": "file-0001", "recorded_at": "2026-12-01T10:00:00+09:00"}
    first = client.post("/api/v1/ingest", data=form,
                        files={"file": ("0001.wav", wav_bytes(), "audio/wav")}, headers=auth(device_token))
    assert first.status_code == 200, first.text
    assert first.json()["skipped"] is False

    again = client.post("/api/v1/ingest", data=form,
                        files={"file": ("0001.wav", wav_bytes(), "audio/wav")}, headers=auth(device_token))
    assert again.json()["skipped"] is True
    assert again.json()["recording_id"] == first.json()["recording_id"]

    rec = client.get(f"/api/v1/recordings/{first.json()['recording_id']}", headers=auth(token)).json()
    assert rec["sync_source"] == "device"
    assert rec["status"] == "done"

    devices = client.get("/api/v1/devices/", headers=auth(token)).json()
    assert [d["device_name"] for d in devices] == ["Desk recorder"]


def test_ingest_requires_auth(client):
    r = client.post("/api/v1/ingest", data={"device_id": "x"},
                    files={"file": ("a.wav", wav_bytes(), "audio/wav")})
    assert r.status_code == 401
