# Third-party notices

AI Voice Capture is licensed under Apache-2.0 (see [LICENSE](LICENSE)). It depends on the
third-party software below, which keeps its own license. Nothing here is vendored into the
repository: packages are installed by pip / pnpm / Docker at build time.

GPL / AGPL: none of the libraries linked into the server, admin UI or iOS app are GPL or AGPL.
The Docker image *runs* the `ffmpeg` command-line tool from Debian (LGPL-2.1+ / GPL-2.0+
depending on build options) as a separate process for audio decoding; it is not linked.

## Server (Python, `server/requirements.txt`)

| Package | License |
|---|---|
| fastapi | MIT |
| starlette | BSD-3-Clause |
| uvicorn (+ httptools, uvloop, watchfiles, websockets) | BSD-3-Clause / MIT / Apache-2.0 |
| SQLAlchemy | MIT |
| asyncpg | Apache-2.0 |
| pydantic, pydantic-core, pydantic-settings | MIT |
| email-validator | Unlicense |
| python-jose (+ ecdsa, rsa, pyasn1) | MIT / Apache-2.0 / BSD-2-Clause |
| cryptography | Apache-2.0 OR BSD-3-Clause |
| passlib | BSD |
| bcrypt | Apache-2.0 |
| python-multipart | Apache-2.0 |
| aiofiles | Apache-2.0 |
| httpx, httpcore | BSD-3-Clause |
| anthropic | MIT |
| python-dotenv | BSD-3-Clause |
| sherpa-onnx | Apache-2.0 |
| numpy | BSD-3-Clause |
| certifi | MPL-2.0 |

Test-only (`server/requirements-dev.txt`): pytest (MIT), pytest-asyncio (Apache-2.0), aiosqlite (MIT).

### Model downloaded at build time

| Model | Source | License |
|---|---|---|
| 3D-Speaker CAM++ speaker embedding (`3dspeaker_speech_campplus_sv_zh_en_16k-common_advanced.onnx`) | sherpa-onnx GitHub release | Apache-2.0 |

## Admin UI (`server/admin/package.json`)

| Package | License |
|---|---|
| react, react-dom | MIT |
| react-router-dom | MIT |
| antd, @ant-design/icons | MIT |
| axios | MIT |
| recharts | MIT |
| dayjs | MIT |
| i18next, react-i18next | MIT |
| vite, @vitejs/plugin-react (build only) | MIT |

## iOS app

Apple system frameworks only (SwiftUI, AVFoundation, Speech, EventKit, UserNotifications,
UniformTypeIdentifiers). No third-party packages.

## Container images

`python:3.12-slim`, `postgres:16-alpine`, `nginx:alpine`, `node:20-alpine` (build stage) — each under its upstream licenses.
