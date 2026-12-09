"""
LLM notes service.
One call extracts summary, key points, to-dos, tags, people, places, numbers, risks and reminders.
"""
import anthropic
import httpx
import json
import time
import logging
from app.core.config import settings
from app.services.ai_config import llm_config

logger = logging.getLogger(__name__)

# Each scene keeps the same JSON shape and only changes what to focus on.
SCENE_GUIDANCE = {
    "general": "あなたは録音内容を分析するアシスタントです。録音を丁寧に読み解き、価値のある情報をすべて抽出してください。",
    "sales": (
        "あなたは営業・顧客フォローのアシスタントです。この録音は顧客とのやり取りです。特に次を重視してください。\n"
        "- summary：顧客の主なニーズと今回のやり取りの要点\n"
        "- key_points：顧客の関心事、課題、懸念\n"
        "- action_items：こちらが約束したこと、フォローが必要な事項（content=事項, assignee=担当者, deadline=期限）\n"
        "- reminders：次回フォローの日時と内容\n"
        "- people_mentioned：顧客側・自社側の関係者\n"
        "- tags：業種・製品・ニーズのキーワード"
    ),
    "meeting": (
        "あなたは議事録アシスタントです。この会議の録音を議事録にまとめてください。\n"
        "- summary：議事録（背景、議論、結論）\n"
        "- key_points：主な決定事項と論点\n"
        "- action_items：会議で出た ToDo。担当者（assignee）と期限（deadline）を必ず付ける\n"
        "- people_mentioned：参加者・主要な関係者\n"
        "- reminders：フォローやリマインドが必要な事項"
    ),
    "schedule": (
        "あなたは個人秘書です。録音からすべての予定・約束を抜き出してください。\n"
        "- action_items と reminders：予定ごとに content=やること／会う人, deadline/due_time=具体的な日時（「金曜の午後 3 時」などはできるだけ明確な日時に）\n"
        "- summary：直近の予定の概要\n"
        "- people_mentioned：会う相手\n"
        "- key_numbers：関係する時刻・場所"
    ),
}

LANGUAGE_NAMES = {"ja": "日本語", "en": "English", "zh": "中文", "ko": "한국어"}


def build_prompt(transcript: str, scene: str = "general", reference_time: str | None = None,
                 language: str | None = None) -> str:
    intro = SCENE_GUIDANCE.get(scene, SCENE_GUIDANCE["general"])
    time_ref = f"（現在の基準時刻は {reference_time} です）" if reference_time else ""
    lang = language or settings.NOTES_LANGUAGE
    lang_name = LANGUAGE_NAMES.get(lang, lang)
    return ANALYSIS_PROMPT.format(intro=intro, transcript=transcript, time_ref=time_ref, language=lang_name)


ANALYSIS_PROMPT = """{intro}

文字起こし：
{transcript}

# 分析の原則（必ず守ること）
1. **理解してから抽出する**：まずこの録音が何の話か（場面、テーマ、登場人物）を判断し、それに基づいて抽出する。
2. **量より質**：**明確・具体的で価値のある**内容だけを抽出する。雑談、あいさつ、口ぐせ、あいまいな話や仮定の話を ToDo や要点にしない。該当する内容がなければ空配列 [] を返し、数合わせで作らない。
3. **重複をまとめる**：同じことは 1 件だけにし、簡潔に書く。
4. **3 種類を区別する**（1 つの事柄は 1 種類にだけ入れる）：
   - action_items（ToDo）：誰かが実行すべき具体的な作業。
   - reminders（リマインド）：日時に結びつき、その時に知らせるべきこと（約束、締め切り、再訪問）。できるだけ日時を付ける。
   - key_points（要点）：覚えておくべき情報・結論・事実。それ自体は行動を伴わない。
5. **insight（分析のまとめ）**：2〜4 文の文章で、この録音が何についてのもので、どんな重要な内容があり、だから以下の要点と ToDo になる、と説明する。箇条書きではなく、アシスタントが報告するように書く。

出力の言語：{language}

次の JSON だけを返すこと（前後に余計な文章を付けない）：

{{
  "insight": "2〜4 文の分析のまとめ（原則 5）",
  "summary": "要約（200 字以内）",
  "key_points": ["要点 1（情報・結論。行動は含めない）"],
  "action_items": [
    {{"content": "具体的な ToDo（動作）", "assignee": "担当者または null", "deadline": "期限の原文または null", "due_iso": "ISO8601 または null", "priority": "high/medium/low"}}
  ],
  "reminders": [
    {{"content": "その時に知らせること", "due_time": "日時の原文または null", "due_iso": "ISO8601 または null"}}
  ],
  "commitments": [
    {{"who": "約束した人（「私」または相手の名前）", "to": "相手（空でも可）", "content": "約束した内容", "due_iso": "ISO8601 または null"}}
  ],
  "tags": ["タグ 1"],
  "category": "meeting/learning/idea/personal/work/other",
  "people_mentioned": ["人名 1"],
  "places_mentioned": ["場所 1"],
  "key_numbers": ["重要な数字 1"],
  "risks": ["リスク 1"],
  "sentiment": "positive/neutral/negative",
  "importance": 3
}}

importance：1=重要でない … 5=とても重要。
{time_ref}「金曜の午後 3 時」「来週月曜」などの相対的な日時は絶対日時の ISO8601（YYYY-MM-DDTHH:MM:SS）に直して due_iso に入れ、確定できなければ null にする。
繰り返しますが、量より質です。該当がなければ空にし、中身のない項目を並べないでください。"""


class AIService:
    def __init__(self):
        self._client = None
        self._client_sig = None

    def _get_anthropic_client(self, api_key: str, base_url: str):
        """Cache the client per key+base_url; rebuild when config changes."""
        sig = (api_key, base_url)
        if self._client is None or self._client_sig != sig:
            self._client = anthropic.Anthropic(api_key=api_key, base_url=base_url)
            self._client_sig = sig
        return self._client

    async def analyze_transcript(self, transcript: str, recording_id: str = None, scene: str = "general", reference_time: str = None) -> dict:
        """
        Analyze a transcript and return structured results. `scene` sets the extraction focus;
        `reference_time` is used to resolve relative times into absolute ones.
        """
        if not transcript or len(transcript.strip()) < 10:
            return self._empty_result("Transcript too short")

        start_time = time.time()
        cfg = await llm_config()

        if not cfg["api_key"]:
            logger.warning("No LLM API key, using mock analysis")
            result = self._mock_analysis(transcript)
            result["model_used"] = "mock"
        else:
            prompt = build_prompt(transcript[:8000], scene, reference_time)
            try:
                if cfg["provider"] == "anthropic":
                    result = self._analyze_anthropic(prompt, cfg)
                else:
                    result = await self._analyze_openai(prompt, cfg)
                result["model_used"] = cfg["model"]
            except Exception as e:
                logger.error(f"LLM analysis failed: {e}")
                result = self._empty_result(f"LLM error: {e}")
                result["model_used"] = cfg["model"]

        result["analysis_duration"] = int((time.time() - start_time) * 1000)
        return result

    def _analyze_anthropic(self, prompt: str, cfg: dict) -> dict:
        """Anthropic native API."""
        client = self._get_anthropic_client(cfg["api_key"], cfg["base_url"])
        message = client.messages.create(
            model=cfg["model"],
            max_tokens=cfg["max_tokens"],
            messages=[{"role": "user", "content": prompt}],
        )
        content = message.content[0].text
        tokens_used = message.usage.input_tokens + message.usage.output_tokens
        return self._parse_json(content, tokens_used)

    async def _analyze_openai(self, prompt: str, cfg: dict) -> dict:
        """OpenAI-compatible /chat/completions."""
        url = f"{cfg['base_url']}/chat/completions"
        headers = {
            "Authorization": f"Bearer {cfg['api_key']}",
            "Content-Type": "application/json",
        }
        body = {
            "model": cfg["model"],
            "max_tokens": cfg["max_tokens"],
            "messages": [{"role": "user", "content": prompt}],
        }
        async with httpx.AsyncClient(timeout=120.0) as client:
            resp = await client.post(url, headers=headers, json=body)
            resp.raise_for_status()
            data = resp.json()
        content = data["choices"][0]["message"]["content"]
        usage = data.get("usage", {})
        tokens_used = usage.get("total_tokens", 0)
        return self._parse_json(content, tokens_used)

    async def analyze_freeform(self, prompt: str, max_tokens: int = 600) -> str | None:
        """Free-text generation (no JSON), e.g. for the user portrait."""
        cfg = await llm_config()
        if not cfg["api_key"]:
            return None
        if cfg["provider"] == "anthropic":
            client = self._get_anthropic_client(cfg["api_key"], cfg["base_url"])
            msg = client.messages.create(
                model=cfg["model"], max_tokens=max_tokens,
                messages=[{"role": "user", "content": prompt}],
            )
            return msg.content[0].text if msg.content else None
        else:
            url = f"{cfg['base_url']}/chat/completions"
            async with httpx.AsyncClient(timeout=120.0) as client:
                resp = await client.post(
                    url,
                    headers={"Authorization": f"Bearer {cfg['api_key']}", "Content-Type": "application/json"},
                    json={"model": cfg["model"], "max_tokens": max_tokens,
                          "messages": [{"role": "user", "content": prompt}]},
                )
                resp.raise_for_status()
                data = resp.json()
            return data["choices"][0]["message"]["content"]

    def _parse_json(self, content: str, tokens_used: int) -> dict:
        """Parse structured JSON from the LLM response."""
        try:
            if "```json" in content:
                content = content.split("```json")[1].split("```")[0]
            elif "```" in content:
                content = content.split("```")[1].split("```")[0]
            data = json.loads(content.strip())
            data["tokens_used"] = tokens_used
            data["status"] = "done"
            return data
        except json.JSONDecodeError as e:
            logger.error(f"Failed to parse LLM response: {e}\nContent: {content[:200]}")
            return self._empty_result(f"JSON parse error: {e}")

    def _mock_analysis(self, transcript: str) -> dict:
        """Placeholder notes used when no LLM API key is configured."""
        word_count = len(transcript)
        return {
            "insight": "[Mock] LLM の API キーが未設定のため、サンプルのまとめを表示しています。",
            "summary": f"[Mock] 約 {word_count} 文字の録音です。LLM_API_KEY を設定すると実際の要約が作られます。",
            "key_points": ["[Mock] 要点はここに入ります"],
            "action_items": [{"content": "LLM_API_KEY を設定する", "assignee": None, "deadline": None, "priority": "high"}],
            "tags": ["mock"],
            "category": "other",
            "people_mentioned": [],
            "places_mentioned": [],
            "key_numbers": [],
            "risks": [],
            "reminders": [],
            "commitments": [],
            "sentiment": "neutral",
            "importance": 3,
            "tokens_used": 0,
            "status": "done",
        }

    def _empty_result(self, error: str = None) -> dict:
        return {
            "insight": None,
            "summary": None,
            "key_points": [],
            "action_items": [],
            "tags": [],
            "category": None,
            "people_mentioned": [],
            "places_mentioned": [],
            "key_numbers": [],
            "risks": [],
            "reminders": [],
            "commitments": [],
            "sentiment": None,
            "importance": 1,
            "tokens_used": 0,
            "status": "error",
            "error_message": error,
        }


ai_service = AIService()
