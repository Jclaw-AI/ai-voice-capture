# Changelog

このプロジェクトの主な変更を記録します。形式は [Keep a Changelog](https://keepachangelog.com/ja/1.1.0/)、バージョンは [Semantic Versioning](https://semver.org/lang/ja/) に従います。

All notable changes to this project are documented here. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and versions follow [Semantic Versioning](https://semver.org/).

## [Unreleased]

### 修正 / Fixed
- CI: 管理画面ジョブで pnpm のバージョンを `server/admin/package.json` から読むように修正 / CI: admin job reads the pnpm version from `server/admin/package.json`

## [0.1.0] - 2026-12-09

### 追加 / Added
- 最初の公開リリース / Initial public release
- 録音 → 文字起こし → AI ノート（要約・要点・ToDo・リマインド・約束）のサーバー（FastAPI + PostgreSQL、`docker compose up`） / Server for recording → transcript → AI notes (summary, key points, to-dos, reminders, commitments), FastAPI + PostgreSQL via `docker compose up`
- SwiftUI の iOS アプリ（クラウドモードと端末だけのローカルモード） / SwiftUI iOS app with cloud mode and on-device local mode
- 録音ソース：iPhone のマイク、音声ファイルの読み込み、外部デバイス用の `POST /api/v1/ingest` とデバイス用トークン / Recording sources: iPhone mic, file import, and `POST /api/v1/ingest` with device tokens for external devices
- フォルダー監視アダプターのサンプル（`adapters/folder-watch`） / Example folder-watch adapter
- AI の接続先を LLM・ASR・埋め込みで個別に設定（LLM の既定は APIRouter）、管理画面から変更可能 / Separate LLM, ASR and embedding endpoints (LLM defaults to APIRouter), editable in the admin panel
- 偽の OpenAI 互換サーバーでの通しテストと `demo` プロファイル / End-to-end tests and a `demo` compose profile with a fake OpenAI-compatible server

[Unreleased]: https://github.com/Jclaw-AI/ai-voice-capture/compare/v0.1.0...HEAD
[0.1.0]: https://github.com/Jclaw-AI/ai-voice-capture/releases/tag/v0.1.0
