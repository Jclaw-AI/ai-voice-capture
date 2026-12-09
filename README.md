<p align="center">
  <img src="docs/brand/hero.png" alt="ai-voice-capture — 録音を文字起こしして、要点と ToDo に AI で整理するセルフホスト型アプリ（iOS + サーバー）" width="100%">
</p>

<p align="center"><b>録音を文字起こしして、要点と ToDo に AI で整理するセルフホスト型アプリ（iOS + サーバー）</b></p>

<p align="center">
  <a href="https://github.com/Jclaw-AI/ai-voice-capture/actions/workflows/ci.yml"><img alt="CI" src="https://img.shields.io/github/actions/workflow/status/Jclaw-AI/ai-voice-capture/ci.yml?branch=main&style=for-the-badge&label=CI&labelColor=0A0D14&color=00D2FF"></a>
  <a href="LICENSE"><img alt="License" src="https://img.shields.io/badge/License-Apache_2.0-2E5BFF?style=for-the-badge&labelColor=0A0D14"></a>
  <a href="https://apirouter.jp/register?aff=jclawai-ai-voice-capture&utm_source=github&utm_medium=readme&utm_campaign=ai-voice-capture"><img alt="Powered by APIRouter" src="https://img.shields.io/badge/Powered_by-APIRouter-2E5BFF?style=for-the-badge&labelColor=0A0D14"></a>
  <a href="https://jclawai.net"><img alt="JClawAI" src="https://img.shields.io/badge/JClawAI-open_source-00D2FF?style=for-the-badge&labelColor=0A0D14"></a>
</p>

<p align="center"><b>日本語</b> · <a href="README.en.md">English</a> · <a href="#クイックスタート">クイックスタート</a> · <a href="https://jclawai.net">jclawai.net</a></p>


## 特長

録音して、置いておくだけ。**文字起こし → AI が要約・要点・ToDo・リマインド・約束に整理** → 人物や ToDo から後で振り返れる、セルフホスト型のボイスメモです。

- **録音 → 文字起こし → AI ノート**：会議、商談、思いつきのメモを、要約・要点・ToDo（担当者と期限つき）・リマインド・約束に自動で整理。場面（通常 / 商談 / 会議 / 予定）ごとに抽出の重点を変えられます
- **振り返り**：ToDo 一覧、人物ごとのタイムライン、最近のまとめ、「録音に質問する」（検索 + 回答 + 出典）
- **話者の識別（実験的）**：一度名前を付けた人を声紋で自動ラベル付け（CPU だけで動く小さなモデル）。話者分離の結果を返す ASR が必要です（下記「技術的なポイント」）
- **録音ソースは 3 つ**：iPhone のマイク、音声ファイルの読み込み、外部デバイスからのアップロード（[アダプター](adapters/)）
- **セルフホスト**：サーバーは `docker compose up` ひとつ。データは自分のサーバーにだけ保存。iOS アプリには端末だけで使えるローカルモードもあります
- **AI の接続先は自由**：LLM は OpenAI 互換 API（既定は [APIRouter](https://apirouter.jp/register?aff=jclawai-ai-voice-capture&utm_source=github&utm_medium=readme&utm_campaign=ai-voice-capture)）、文字起こしは別に設定。管理画面からも変更できます

## 構成

```
ios/        SwiftUI の iOS アプリ（iOS 17+）
server/     FastAPI + PostgreSQL のサーバーと管理画面（React）
adapters/   外部デバイス用のアダプターのサンプル
```

```
iPhone マイク / ファイル ─┐
                          ├─▶ サーバー ─▶ ASR（文字起こし）─▶ LLM（AI ノート）─▶ iOS アプリ・管理画面
外部デバイス ─ アダプター ─┘     POST /api/v1/ingest
```

## クイックスタート

```bash
git clone https://github.com/Jclaw-AI/ai-voice-capture.git
cd ai-voice-capture
cp .env.example .env     # LLM_API_KEY と ASR_API_KEY を設定
docker compose up -d --build
```

- API ドキュメント：http://localhost:8090/docs
- 管理画面：http://localhost:8090/admin/ （**最初に登録したアカウントが管理者** になります。アカウントを作り終えたら `.env` の `ALLOW_REGISTRATION=false` で新規登録を閉じてください）

API キーがなくても起動はできます（文字起こしと AI ノートはサンプル表示になります）。キーなしで処理の流れを試すなら、偽の AI サーバーを使えます：

```bash
docker compose --profile demo up -d --build
# .env に ASR_BASE_URL=http://fake-ai:8000/v1  LLM_BASE_URL=http://fake-ai:8000/v1
#        ASR_API_KEY=demo  LLM_API_KEY=demo を設定して docker compose up -d
```

### iOS アプリ

1. `ios/VoiceCapture.xcodeproj` を Xcode 16 以降で開く
2. Signing & Capabilities で自分の Team を選び、Bundle Identifier（既定は `com.example.voicecapture`）を自分のものに変える
3. 実行してログイン画面で **クラウドモード** を選び、サーバーのアドレス（例 `http://<PC の IP アドレス>:8090`）を入力して登録

既定のサーバーアドレスは Build Settings の `DEFAULT_SERVER_URL` で変えられます。本番では HTTPS で公開し、`Info.plist` の `NSAllowsArbitraryLoads` を外してください。

### 外部の録音デバイスをつなぐ

このリポジトリには、特定メーカーの録音デバイス用ドライバーは **含まれていません**。
ハードウェアを使いたい場合は、**ご自身で購入した、オープンな接続方法（USB ストレージ、ネットワーク共有、公開 API など）を持つ録音デバイス** を用意し、この仕組みで接続してください。

1. アプリの **ソース → デバイス用トークンを発行**（または `POST /api/v1/auth/device-token`）
2. アダプターから `POST /api/v1/ingest` に音声ファイルを送る

```bash
curl -H "Authorization: Bearer $TOKEN" \
  -F file=@memo.wav -F device_id=my-recorder -F external_id=0001 \
  http://localhost:8090/api/v1/ingest
```

フォルダーを監視してアップロードするサンプル [`adapters/folder-watch`](adapters/folder-watch/) があります。仕様は [adapters/README.md](adapters/README.md) を参照してください。

## API の設定

`.env`（または管理画面の「AI 設定」）で、3 つの AI 接続先を別々に設定します。管理画面の値が優先されます。

| 用途 | 変数 | 既定値 |
|---|---|---|
| AI ノート（LLM） | `LLM_BASE_URL` / `LLM_API_KEY` / `LLM_MODEL` | `https://apirouter.jp/v1` / – / `gpt-4o-mini` |
| | `LLM_PROVIDER` | `openai`（OpenAI 互換）。`anthropic` にすると Anthropic Messages API |
| | `NOTES_LANGUAGE` | `ja`（ノートの言語。`en`、`zh` なども可） |
| 文字起こし（ASR） | `ASR_BASE_URL` / `ASR_API_KEY` / `ASR_MODEL` / `ASR_LANGUAGE` | `https://api.openai.com/v1` / – / `whisper-1` / `ja` |
| 検索用の埋め込み | `EMBED_BASE_URL` / `EMBED_API_KEY` / `EMBED_MODEL` | LLM と同じ接続先 / – / `text-embedding-3-small` |

**文字起こしは APIRouter を既定にしていません。** APIRouter の公開モデル一覧には文字起こし（音声認識）モデルがないためです。OpenAI 互換の `/audio/transcriptions` を持つサービス（OpenAI、Groq、自前の Whisper サーバーなど）を設定してください。

## Powered by APIRouter

このリポジトリの開発・テスト・デモで使っている AI ノート用の LLM は、[APIRouter](https://apirouter.jp/?utm_source=github&utm_medium=readme&utm_campaign=ai-voice-capture) が提供しています。要約・ToDo 抽出に使うチャットモデルと、検索用の埋め込みモデルを、1 つのキーでまとめて呼び出せます。

APIRouter は JClawAI を運営するチームが提供しているサービスです。AI Voice Capture 自体は OpenAI / Anthropic 互換の API ならどれでも動くので、公式 API やほかの互換サービスもそのまま使えます。

## 技術的なポイント

- **録音ソースを抽象化**：アプリのマイク、ファイル読み込み、外部デバイスはすべて同じ処理の流れに入ります。外部デバイスは標準の音声ファイルを `/api/v1/ingest` に送るだけで、`external_id` で重複を防ぐので、アダプターは何度再送しても安全です
- **AI の接続先を 3 つに分離**：LLM・ASR・埋め込みを別々に設定でき、管理画面で変えるとサーバーを再起動せずに反映されます（DB の値 > 環境変数 > 既定値）
- **量より質のプロンプト**：雑談やあいさつを ToDo にしない、ToDo・リマインド・要点を 1 件ずつ排他的に分ける、相対的な日時（「来週月曜」）を録音時刻から ISO 8601 に直す、といったルールを 1 回の呼び出しで JSON に出させます
- **CPU だけで動く話者識別**：sherpa-onnx と 3D-Speaker の小さなモデル（約 27 MB）で声紋を作り、最も近い人と 2 番目の差が小さいときは自動で名前を付けません。ユーザーが確認した名前だけを学習します。ただし話者ごとの区間（`speaker_segments`）を返す ASR が前提で、標準の Whisper 互換 API は返さないため、既定の設定ではこの機能は動きません
- **API キーなしでも動く**：キーがなければサンプルの結果を返し、テストは偽の OpenAI 互換サーバーで「アップロード → 文字起こし → ノート」を通しで検証しています

## 関連プロジェクト

- [ai-call-notes](https://github.com/Jclaw-AI/ai-call-notes)：**通話**の録音を AI ノートにするサーバー。電話の録音ならこちら

## 免責事項

- 録音する前に、録音される人の同意を得てください。録音・文字起こし・AI 処理に関する同意の取得と、各国・地域の法令（個人情報保護法、盗聴・録音に関する法令など）の遵守は、**利用者ご自身の責任** です
- 音声と文字起こしは、設定した ASR / LLM の提供者に送信されます。各提供者の利用規約とデータの扱いを確認してください
- このソフトウェアは現状のまま提供され、文字起こしや AI ノートの正確さは保証しません（[LICENSE](LICENSE) を参照）
- 特定メーカーの録音デバイスとの互換性は保証しません。デバイスの利用は、そのデバイスの利用規約に従ってください

## コントリビュート

Issue や Pull Request を歓迎します。[CONTRIBUTING.md](CONTRIBUTING.md) をご覧ください。
質問や雑談は [JClawAI コミュニティ](https://jclawai.net) へどうぞ。

## ライセンス

[Apache-2.0](LICENSE)

---

<a href="https://jclawai.net">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/brand/logotype-dark-bg.svg">
    <img alt="JClawAI" src="docs/brand/logotype.svg" width="140">
  </picture>
</a>

日本の AI ビルダーのための、オープンソースとコミュニティ。 Powered by [APIRouter](https://apirouter.jp/register?aff=jclawai-ai-voice-capture&utm_source=github&utm_medium=readme&utm_campaign=ai-voice-capture).
