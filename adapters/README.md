# Recording-source adapters / 録音ソースのアダプター

このリポジトリには、特定メーカーの録音デバイス用ドライバーは **含まれていません**。
外部の録音デバイスをつなぐときは、ご自身で購入した **オープンな接続方法（USB ストレージ、Wi-Fi 共有、公開 API など）を持つデバイス** を使い、小さな「アダプター」で音声ファイルをサーバーに送ってください。

This repository ships **no vendor device drivers**. To use an external recorder, pick a device you own that exposes its recordings through an open interface (USB mass storage, a network share, a documented API…) and write a small adapter that sends standard audio files to the server.

## Ingest API

```
POST /api/v1/ingest            (multipart/form-data)
Authorization: Bearer <device token>
```

| Field | Required | Description |
|---|---|---|
| `file` | ✓ | wav / mp3 / m4a / aac / ogg / opus / flac |
| `device_id` | ✓ | Stable id you choose for the device. Registered on first upload |
| `device_name` | | Display name shown in the app |
| `external_id` | | Per-file id on the device. Same id → stored and analysed only once |
| `recorded_at` | | ISO 8601 start time |
| `duration` | | Seconds |
| `scene` | | `general` / `sales` / `meeting` / `schedule` (changes what the AI focuses on) |

Response: `{"recording_id": "...", "status": "uploaded", "skipped": false}`

Get a device token from the iOS app (**ソース → デバイス用トークンを発行**) or:

```bash
curl -X POST "$SERVER/api/v1/auth/device-token?name=desk" -H "Authorization: Bearer $LOGIN_TOKEN"
```

If your device records in a proprietary codec, convert it to a standard format inside your adapter (for example with `ffmpeg`) before uploading.

## Examples

| Adapter | What it does |
|---|---|
| [`folder-watch/`](folder-watch/) | Watches a folder (a mounted recorder, a synced folder…) and uploads new audio files. Python standard library only |
| `curl` | `curl -H "Authorization: Bearer $TOKEN" -F file=@memo.wav -F device_id=my-recorder $SERVER/api/v1/ingest` |
