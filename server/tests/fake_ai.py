"""
A fake OpenAI-compatible server for trying the pipeline without real API keys.

Implements just enough of:
  POST /v1/audio/transcriptions  -> fixed Japanese transcript
  POST /v1/chat/completions      -> fixed notes JSON
  POST /v1/embeddings            -> deterministic small vectors

Run:  uvicorn fake_ai:app --app-dir server/tests --port 9000
"""
import hashlib
import json

from fastapi import FastAPI, File, Form, Request, UploadFile

app = FastAPI(title="fake-ai")

TRANSCRIPT = (
    "今日は新しいアプリのリリースについて話しました。"
    "田中さんが来週の金曜日までにテスト計画をまとめます。"
    "予算は 50 万円で確定です。月曜の 10 時にもう一度打ち合わせをします。"
)

NOTES = {
    "insight": "新アプリのリリース準備についての打ち合わせです。テスト計画の担当と予算が決まり、次回の打ち合わせも設定されました。",
    "summary": "新アプリのリリースに向けて、テスト計画の担当、予算 50 万円、次回打ち合わせの日程を決めた。",
    "key_points": ["予算は 50 万円で確定"],
    "action_items": [
        {"content": "テスト計画をまとめる", "assignee": "田中さん", "deadline": "来週の金曜日", "due_iso": None, "priority": "high"}
    ],
    "reminders": [{"content": "リリースの打ち合わせ", "due_time": "月曜 10 時", "due_iso": None}],
    "commitments": [{"who": "田中さん", "to": "", "content": "テスト計画をまとめる", "due_iso": None}],
    "tags": ["リリース", "テスト"],
    "category": "meeting",
    "people_mentioned": ["田中さん"],
    "places_mentioned": [],
    "key_numbers": ["50 万円"],
    "risks": [],
    "sentiment": "positive",
    "importance": 4,
}


@app.post("/v1/audio/transcriptions")
async def transcriptions(file: UploadFile = File(...), model: str = Form(...), language: str | None = Form(None),
                         response_format: str | None = Form(None)):
    size = len(await file.read())
    return {"text": TRANSCRIPT, "language": language or "ja", "duration": 12.5, "segments": [],
            "x_fake": {"model": model, "bytes": size}}


@app.post("/v1/chat/completions")
async def chat(request: Request):
    body = await request.json()
    prompt = body["messages"][-1]["content"]
    content = json.dumps(NOTES, ensure_ascii=False) if '"action_items"' in prompt else "ok"
    return {
        "id": "fake", "object": "chat.completion", "model": body.get("model"),
        "choices": [{"index": 0, "message": {"role": "assistant", "content": content}, "finish_reason": "stop"}],
        "usage": {"prompt_tokens": 10, "completion_tokens": 10, "total_tokens": 20},
    }


@app.post("/v1/embeddings")
async def embeddings(request: Request):
    body = await request.json()
    inputs = body["input"] if isinstance(body["input"], list) else [body["input"]]
    data = []
    for i, text in enumerate(inputs):
        h = hashlib.sha256(text.encode()).digest()
        data.append({"object": "embedding", "index": i, "embedding": [b / 255 for b in h[:16]]})
    return {"object": "list", "data": data, "model": body.get("model")}
