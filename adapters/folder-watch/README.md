# folder-watch

フォルダーを監視して、新しい音声ファイルを `/api/v1/ingest` にアップロードするサンプルです。特定のデバイスには依存しません。
Watches a folder and uploads new audio files to `/api/v1/ingest`. Not tied to any device.

```bash
export VOICE_CAPTURE_TOKEN=...   # device token
python3 folder_watch.py --dir /path/to/recordings --server http://localhost:8090 \
    --device-id desk-recorder --device-name "Desk recorder"
```

| Option | Default | |
|---|---|---|
| `--interval` | 30 | Seconds between scans |
| `--settle` | 2 | Seconds a file size must stay unchanged before upload |
| `--once` | | Scan once and exit (for cron / launchd) |
| `--scene` | general | general / sales / meeting / schedule |
| `--delete-after-upload` | | Delete the local file after a successful upload |

Files are identified by a hash of their content, and the server ignores duplicates, so re-running is safe.
