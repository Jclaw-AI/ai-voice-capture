import pytest

from app.services.ai_service import build_prompt


def test_prompt_uses_notes_language():
    p = build_prompt("テスト", scene="meeting", language="en")
    assert "English" in p
    assert "テスト" in p


@pytest.mark.asyncio
async def test_default_llm_endpoint_is_apirouter(monkeypatch):
    from app.core.config import Settings
    s = Settings(_env_file=None, LLM_BASE_URL="https://apirouter.jp/v1")
    assert Settings.model_fields["LLM_BASE_URL"].default == "https://apirouter.jp/v1"
    assert Settings.model_fields["ASR_BASE_URL"].default == "https://api.openai.com/v1"
    assert s.LLM_PROVIDER == "openai"
