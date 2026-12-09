<p align="center">
  <img src="docs/brand/hero.png" alt="ai-voice-capture — Recorder app (iOS + server) you host yourself, that transcribes recordings and turns them into AI notes and to-dos" width="100%">
</p>

<p align="center"><b>Recorder app (iOS + server) you host yourself, that transcribes recordings and turns them into AI notes and to-dos</b></p>

<p align="center">
  <a href="https://github.com/Jclaw-AI/ai-voice-capture/actions/workflows/ci.yml"><img alt="CI" src="https://img.shields.io/github/actions/workflow/status/Jclaw-AI/ai-voice-capture/ci.yml?branch=main&style=for-the-badge&label=CI&labelColor=0A0D14&color=00D2FF"></a>
  <a href="LICENSE"><img alt="License" src="https://img.shields.io/badge/License-Apache_2.0-2E5BFF?style=for-the-badge&labelColor=0A0D14"></a>
  <a href="https://apirouter.jp/register?aff=jclawai-ai-voice-capture&utm_source=github&utm_medium=readme&utm_campaign=ai-voice-capture"><img alt="Powered by APIRouter" src="https://img.shields.io/badge/Powered_by-APIRouter-2E5BFF?style=for-the-badge&labelColor=0A0D14"></a>
  <a href="https://jclawai.net"><img alt="JClawAI" src="https://img.shields.io/badge/JClawAI-open_source-00D2FF?style=for-the-badge&labelColor=0A0D14"></a>
</p>

<p align="center"><a href="README.md">日本語</a> · <b>English</b> · <a href="#quick-start">Quick start</a> · <a href="https://jclawai.net">jclawai.net</a></p>


## Features

Record and forget. **Transcription → AI turns it into a summary, key points, to-dos, reminders and commitments** → look back by person or to-do. Voice notes you host yourself.

- **Recording → transcript → AI notes**: meetings, sales calls and quick memos become a summary, key points, to-dos (with owner and due date), reminders and commitments. Pick a scene (general / sales / meeting / schedule) to change what the AI focuses on
- **Look back**: to-do list, per-person timeline, recent digest, and "ask my recordings" (search + answer + sources)
- **Speaker recognition (experimental)**: people you have named once are labeled by voiceprint (a small CPU-only model). Needs an ASR that returns speaker turns (see Under the hood)
- **Three recording sources**: iPhone microphone, audio file import, and uploads from external devices ([adapters](adapters/))
- **Host it yourself**: one `docker compose up` for the server. Data stays on your server. The iOS app also has an on-device local mode
- **Bring your own AI**: the LLM is any OpenAI-compatible API ([APIRouter](https://apirouter.jp/register?aff=jclawai-ai-voice-capture&utm_source=github&utm_medium=readme&utm_campaign=ai-voice-capture) by default); transcription is configured separately. Both can be changed in the admin panel

## Layout

```
ios/        SwiftUI iOS app (iOS 17+)
server/     FastAPI + PostgreSQL server and admin panel (React)
adapters/   Example adapters for external devices
```

```
iPhone mic / file ─────┐
                       ├─▶ server ─▶ ASR (speech-to-text) ─▶ LLM (AI notes) ─▶ iOS app / admin
device ─ adapter ──────┘    POST /api/v1/ingest
```

## Quick start

```bash
git clone https://github.com/Jclaw-AI/ai-voice-capture.git
cd ai-voice-capture
cp .env.example .env     # set LLM_API_KEY and ASR_API_KEY
docker compose up -d --build
```

- API docs: http://localhost:8090/docs
- Admin panel: http://localhost:8090/admin/ (**the first account you register becomes the admin**; set `ALLOW_REGISTRATION=false` in `.env` once your accounts exist)

The server starts without API keys too (transcripts and notes are placeholders). To try the whole flow without keys, use the fake AI server:

```bash
docker compose --profile demo up -d --build
# put ASR_BASE_URL=http://fake-ai:8000/v1  LLM_BASE_URL=http://fake-ai:8000/v1
#     ASR_API_KEY=demo  LLM_API_KEY=demo in .env, then docker compose up -d
```

### iOS app

1. Open `ios/VoiceCapture.xcodeproj` in Xcode 16 or later
2. Under Signing & Capabilities pick your Team and change the Bundle Identifier (default `com.example.voicecapture`)
3. Run, choose **Cloud mode** on the login screen, enter your server address (e.g. `http://<your-computer-ip>:8090`) and register

Change the default server address with the `DEFAULT_SERVER_URL` build setting. In production, serve the API over HTTPS and remove `NSAllowsArbitraryLoads` from `Info.plist`.

### Connecting an external recorder

This repository ships **no vendor device drivers**.
To use hardware, get **a recorder you own that exposes its recordings through an open interface** (USB mass storage, a network share, a documented API…) and connect it this way:

1. In the app, **Sources → Create a device token** (or `POST /api/v1/auth/device-token`)
2. Have an adapter send audio files to `POST /api/v1/ingest`

```bash
curl -H "Authorization: Bearer $TOKEN" \
  -F file=@memo.wav -F device_id=my-recorder -F external_id=0001 \
  http://localhost:8090/api/v1/ingest
```

[`adapters/folder-watch`](adapters/folder-watch/) is an example that watches a folder and uploads new files. The contract is in [adapters/README.md](adapters/README.md).

## API configuration

Three AI endpoints are configured separately in `.env` (or in the admin panel's AI settings, which take precedence).

| Purpose | Variables | Default |
|---|---|---|
| AI notes (LLM) | `LLM_BASE_URL` / `LLM_API_KEY` / `LLM_MODEL` | `https://apirouter.jp/v1` / – / `gpt-4o-mini` |
| | `LLM_PROVIDER` | `openai` (OpenAI-compatible); `anthropic` for the Anthropic Messages API |
| | `NOTES_LANGUAGE` | `ja` (language of the notes; `en`, `zh`, …) |
| Transcription (ASR) | `ASR_BASE_URL` / `ASR_API_KEY` / `ASR_MODEL` / `ASR_LANGUAGE` | `https://api.openai.com/v1` / – / `whisper-1` / `ja` |
| Embeddings for search | `EMBED_BASE_URL` / `EMBED_API_KEY` / `EMBED_MODEL` | same as the LLM / – / `text-embedding-3-small` |

**Transcription does not default to APIRouter**, because APIRouter's public model list has no speech-to-text models. Use any service with an OpenAI-compatible `/audio/transcriptions` endpoint (OpenAI, Groq, your own Whisper server…).

## Powered by APIRouter

The LLM this repository uses for AI notes in development, testing and demos is provided by [APIRouter](https://apirouter.jp/?utm_source=github&utm_medium=readme&utm_campaign=ai-voice-capture): the chat model for summaries and to-do extraction and the embedding model for search, through one key.

APIRouter is run by the team behind JClawAI. AI Voice Capture works with any OpenAI- or Anthropic-compatible API, so official APIs and other compatible services work just as well.

## Under the hood

- **Recording sources are abstracted**: the app mic, file import and external devices all feed the same pipeline. A device just sends a standard audio file to `/api/v1/ingest`; `external_id` de-duplicates, so adapters can retry safely
- **Three separate AI channels**: LLM, ASR and embeddings each have their own endpoint and key; changes in the admin panel apply without a restart (DB > environment > defaults)
- **Quality-over-quantity prompt**: one call returns JSON with rules such as "small talk is not a to-do", "to-dos, reminders and key points are mutually exclusive", and "resolve relative dates (next Monday) against the recording time into ISO 8601"
- **CPU-only speaker recognition**: sherpa-onnx with a small 3D-Speaker model (about 27 MB). If the best match is not clearly ahead of the runner-up, no name is assigned, and only names the user confirms are learned. It needs per-speaker segments (`speaker_segments`) from the ASR; standard Whisper-compatible APIs do not return them, so it is inactive with the default setup
- **Runs without API keys**: missing keys return placeholder results, and the tests run upload → transcript → notes end to end against a fake OpenAI-compatible server

## Related

- [ai-call-notes](https://github.com/Jclaw-AI/ai-call-notes): a server that turns **phone call** recordings into AI notes

## Disclaimer

- Get consent from the people you record. Obtaining consent for recording, transcription and AI processing, and complying with the laws of your country or region (privacy, wiretapping and recording laws), is **your own responsibility**
- Audio and transcripts are sent to the ASR / LLM providers you configure. Check their terms and data handling
- This software is provided as is, with no guarantee that transcripts or AI notes are accurate (see [LICENSE](LICENSE))
- Compatibility with any particular recorder is not guaranteed. Use your device according to its own terms

## Contributing

Issues and pull requests are welcome. See [CONTRIBUTING.md](CONTRIBUTING.md).
For questions and discussion, join the [JClawAI community](https://jclawai.net).

## License

[Apache-2.0](LICENSE)

---

<a href="https://jclawai.net">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/brand/logotype-dark-bg.svg">
    <img alt="JClawAI" src="docs/brand/logotype.svg" width="140">
  </picture>
</a>

Open source and community for AI builders in Japan. Powered by [APIRouter](https://apirouter.jp/register?aff=jclawai-ai-voice-capture&utm_source=github&utm_medium=readme&utm_campaign=ai-voice-capture).
