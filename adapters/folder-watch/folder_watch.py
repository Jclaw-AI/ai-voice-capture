#!/usr/bin/env python3
"""
Example recording-source adapter: watch a folder and upload new audio files.

It is not tied to any device. Point it at wherever your recorder's files show up:
a mounted USB storage folder, a folder your device syncs to over Wi-Fi/SMB/WebDAV,
or a folder another script writes to. Only the Python standard library is used.

    python3 folder_watch.py --dir /Volumes/RECORDER/RECORD \
        --server http://localhost:8090 --token "$VOICE_CAPTURE_TOKEN" \
        --device-id desk-recorder --device-name "Desk recorder"

The token comes from the app (Sources -> Create a device token) or from
POST /api/v1/auth/device-token. Each file is sent once: the server
de-duplicates on external_id, and this script also keeps a small state file.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import mimetypes
import os
import sys
import time
import urllib.error
import urllib.request
import uuid
from datetime import datetime, timezone
from pathlib import Path

AUDIO_EXT = {".wav", ".mp3", ".m4a", ".aac", ".ogg", ".opus", ".flac"}


def file_id(path: Path) -> str:
    """Stable id from content, so renames on the device do not cause re-uploads."""
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()[:32]


def is_stable(path: Path, wait: float) -> bool:
    """Skip files that are still being written."""
    size = path.stat().st_size
    time.sleep(wait)
    return path.exists() and path.stat().st_size == size and size > 0


def multipart(fields: dict[str, str], file_field: str, path: Path) -> tuple[bytes, str]:
    boundary = uuid.uuid4().hex
    parts: list[bytes] = []
    for k, v in fields.items():
        parts.append(f'--{boundary}\r\nContent-Disposition: form-data; name="{k}"\r\n\r\n{v}\r\n'.encode())
    ctype = mimetypes.guess_type(path.name)[0] or "application/octet-stream"
    parts.append(
        f'--{boundary}\r\nContent-Disposition: form-data; name="{file_field}"; filename="{path.name}"\r\n'
        f"Content-Type: {ctype}\r\n\r\n".encode()
    )
    parts.append(path.read_bytes())
    parts.append(f"\r\n--{boundary}--\r\n".encode())
    return b"".join(parts), f"multipart/form-data; boundary={boundary}"


def upload(server: str, token: str, path: Path, ext_id: str, args) -> dict:
    recorded_at = datetime.fromtimestamp(path.stat().st_mtime, tz=timezone.utc).isoformat()
    fields = {
        "device_id": args.device_id,
        "device_name": args.device_name or args.device_id,
        "external_id": ext_id,
        "recorded_at": recorded_at,
        "scene": args.scene,
    }
    body, ctype = multipart(fields, "file", path)
    req = urllib.request.Request(
        server.rstrip("/") + "/api/v1/ingest",
        data=body,
        method="POST",
        headers={"Authorization": f"Bearer {token}", "Content-Type": ctype},
    )
    with urllib.request.urlopen(req, timeout=600) as resp:
        return json.loads(resp.read())


def scan_once(args, state: dict) -> int:
    sent = 0
    for path in sorted(Path(args.dir).rglob("*")):
        if not path.is_file() or path.suffix.lower() not in AUDIO_EXT or path.name.startswith("."):
            continue
        key = f"{path}:{path.stat().st_size}:{int(path.stat().st_mtime)}"
        if key in state["seen"] or not is_stable(path, args.settle):
            continue
        ext_id = file_id(path)
        try:
            result = upload(args.server, args.token, path, ext_id, args)
        except urllib.error.HTTPError as e:
            print(f"! {path.name}: HTTP {e.code} {e.read()[:200]!r}", file=sys.stderr)
            continue
        except urllib.error.URLError as e:
            print(f"! {path.name}: {e.reason}", file=sys.stderr)
            continue
        state["seen"][key] = result.get("recording_id")
        sent += 0 if result.get("skipped") else 1
        print(f"{'=' if result.get('skipped') else '+'} {path.name} -> {result.get('recording_id')}")
        if args.delete_after_upload:
            path.unlink()
    return sent


def main() -> None:
    p = argparse.ArgumentParser(description="Upload audio files from a folder to AI Voice Capture.")
    p.add_argument("--dir", required=True, help="folder to watch (recursively)")
    p.add_argument("--server", default=os.environ.get("VOICE_CAPTURE_SERVER", "http://localhost:8090"))
    p.add_argument("--token", default=os.environ.get("VOICE_CAPTURE_TOKEN"), help="device token")
    p.add_argument("--device-id", default="folder-watch", help="stable id for this source")
    p.add_argument("--device-name", default=None)
    p.add_argument("--scene", default="general", choices=["general", "sales", "meeting", "schedule"])
    p.add_argument("--interval", type=float, default=30, help="seconds between scans")
    p.add_argument("--settle", type=float, default=2, help="seconds a file size must stay unchanged")
    p.add_argument("--once", action="store_true", help="scan once and exit")
    p.add_argument("--delete-after-upload", action="store_true", help="remove the local file after upload")
    p.add_argument("--state", default=None, help="state file (default: <dir>/.voice-capture-state.json)")
    args = p.parse_args()

    if not args.token:
        p.error("--token or VOICE_CAPTURE_TOKEN is required")
    state_path = Path(args.state or Path(args.dir) / ".voice-capture-state.json")
    state = json.loads(state_path.read_text()) if state_path.exists() else {"seen": {}}

    while True:
        scan_once(args, state)
        try:
            state_path.write_text(json.dumps(state))
        except OSError:
            pass  # read-only device folder: rely on server-side de-duplication
        if args.once:
            break
        time.sleep(args.interval)


if __name__ == "__main__":
    main()
