"""
AI insights: aggregates the people graph, todos and user portrait across all of a user's analyzed recordings.
"""
import hashlib
import logging
from fastapi import APIRouter, Depends
from pydantic import BaseModel
from sqlalchemy import select, desc
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.database import get_db
from app.middleware.auth import get_current_user
from app.models.user import User
from app.models.analysis import Analysis
from app.models.recording import Recording
from app.models.todo_state import TodoState
from app.core.config import settings
from app.services.ai_service import ai_service, LANGUAGE_NAMES

logger = logging.getLogger(__name__)
router = APIRouter(prefix="/insights", tags=["Insights"])


def _todo_key(recording_id: str, content: str) -> str:
    h = hashlib.md5(f"{recording_id}|{content}".encode("utf-8")).hexdigest()[:16]
    return f"{recording_id}:{h}"


async def _user_analyses(db: AsyncSession, user_id: str, limit: int = 200):
    q = (
        select(Analysis)
        .join(Recording, Analysis.recording_id == Recording.id)
        .where(Recording.user_id == user_id, Analysis.status == "done")
        .order_by(desc(Analysis.created_at))
        .limit(limit)
    )
    return (await db.execute(q)).scalars().all()



_FALLBACK = {
    "no_recordings": {"ja": "検索できる録音がまだありません。", "en": "There are no recordings to search yet."},
    "unavailable": {"ja": "（今は回答できません。AI 設定を確認してください。）",
                    "en": "(Unable to answer right now. Please check the AI settings.)"},
}


def _msg(key: str) -> str:
    m = _FALLBACK[key]
    return m.get(settings.NOTES_LANGUAGE, m["en"])

@router.get("/people", summary="People graph (by mention count)")
async def people_graph(
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    analyses = await _user_analyses(db, current_user.id)
    counts: dict[str, int] = {}
    for a in analyses:
        for p in (a.people_mentioned or []):
            if isinstance(p, str) and p.strip():
                name = p.strip()
                counts[name] = counts.get(name, 0) + 1
    people = [{"name": k, "count": v} for k, v in sorted(counts.items(), key=lambda kv: kv[1], reverse=True)]
    return {"people": people[:60]}


@router.get("/todos", summary="All todos (with checked state)")
async def todos(
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    # Analyses with their recordings (to show which recording each todo came from)
    q = (
        select(Analysis, Recording)
        .join(Recording, Analysis.recording_id == Recording.id)
        .where(Recording.user_id == current_user.id, Analysis.status == "done")
        .order_by(desc(Analysis.created_at))
        .limit(200)
    )
    pairs = (await db.execute(q)).all()
    # Checked state
    rows = (await db.execute(
        select(TodoState).where(TodoState.user_id == current_user.id)
    )).scalars().all()
    done_map = {r.todo_key: r.done for r in rows}

    items = []
    for a, rec in pairs:
        rec_time = rec.recorded_at or rec.created_at
        for it in (a.action_items or []):
            if not isinstance(it, dict):
                continue
            content = it.get("content") or it.get("task") or ""
            if not content.strip():
                continue
            key = _todo_key(a.recording_id, content)
            items.append({
                "key": key,
                "content": content,
                "assignee": it.get("assignee"),
                "deadline": it.get("deadline") or it.get("due") or it.get("due_time"),
                "due_iso": it.get("due_iso"),
                "priority": it.get("priority"),
                "recording_id": a.recording_id,
                "recording_title": rec.file_name,
                "recording_time": rec_time.isoformat() if rec_time else None,
                "scene": getattr(rec, "scene", None),
                "done": done_map.get(key, False),
            })
    items.sort(key=lambda x: (x["done"], ))
    return {"todos": items}


@router.get("/digest", summary="Recent digest (stats + narrative)")
async def digest(
    days: int = 7,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    from datetime import datetime, timedelta, timezone
    since = datetime.now(timezone.utc) - timedelta(days=days)
    q = (
        select(Analysis, Recording)
        .join(Recording, Analysis.recording_id == Recording.id)
        .where(Recording.user_id == current_user.id, Analysis.status == "done",
               Recording.created_at >= since)
        .order_by(desc(Analysis.created_at)).limit(100)
    )
    pairs = (await db.execute(q)).all()
    rec_count = len(pairs)
    tag_counts, people_counts = {}, {}
    todo_total = 0
    summaries = []
    for a, rec in pairs:
        for t in (a.tags or []):
            tag_counts[t] = tag_counts.get(t, 0) + 1
        for p in (a.people_mentioned or []):
            people_counts[p] = people_counts.get(p, 0) + 1
        todo_total += len(a.action_items or [])
        if a.summary:
            summaries.append(a.summary)
    top_tags = [k for k, _ in sorted(tag_counts.items(), key=lambda kv: kv[1], reverse=True)[:8]]
    top_people = [k for k, _ in sorted(people_counts.items(), key=lambda kv: kv[1], reverse=True)[:8]]
    # Pending todo count
    done_rows = (await db.execute(select(TodoState).where(TodoState.user_id == current_user.id))).scalars().all()
    done_keys = {r.todo_key for r in done_rows if r.done}
    pending = 0
    for a, rec in pairs:
        for it in (a.action_items or []):
            c = it.get("content") if isinstance(it, dict) else None
            if c and _todo_key(rec.id, c) not in done_keys:
                pending += 1

    # Narrative is not generated here, so the digest stays fast.
    return {
        "days": days, "recording_count": rec_count, "todo_total": todo_total,
        "pending_todos": pending, "top_tags": top_tags, "top_people": top_people,
        "narrative": None,
    }


class FeedbackIn(BaseModel):
    item_key: str
    vote: str   # up / down


@router.post("/feedback", summary="Vote on an insight item")
async def feedback(
    body: FeedbackIn,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    from app.models.glossary import InsightFeedback
    vote = body.vote if body.vote in ("up", "down") else "up"
    row = (await db.execute(
        select(InsightFeedback).where(
            InsightFeedback.user_id == current_user.id, InsightFeedback.item_key == body.item_key)
    )).scalar_one_or_none()
    if row:
        row.vote = vote
    else:
        db.add(InsightFeedback(user_id=current_user.id, item_key=body.item_key, vote=vote))
    await db.commit()
    return {"ok": True}


@router.get("/person", summary="Person timeline (recordings / commitments related to a person)")
async def person_timeline(
    name: str,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    name = (name or "").strip()
    if not name:
        return {"name": name, "items": [], "commitments": []}
    q = (
        select(Analysis, Recording)
        .join(Recording, Analysis.recording_id == Recording.id)
        .where(Recording.user_id == current_user.id, Analysis.status == "done")
        .order_by(desc(Analysis.created_at))
        .limit(300)
    )
    pairs = (await db.execute(q)).all()
    items, commitments = [], []
    for a, rec in pairs:
        mentioned = name in (a.people_mentioned or [])
        in_speakers = name in list((rec.speaker_labels or {}).values())
        rel_commits = [c for c in (a.commitments or [])
                       if isinstance(c, dict) and (name in str(c.get("who", "")) or name in str(c.get("to", "")))]
        if not (mentioned or in_speakers or rel_commits):
            continue
        rec_time = rec.recorded_at or rec.created_at
        items.append({
            "recording_id": rec.id,
            "title": rec.file_name,
            "time": rec_time.isoformat() if rec_time else None,
            "summary": a.summary,
            "commitments": rel_commits,
        })
        commitments.extend(rel_commits)
    return {"name": name, "count": len(items), "items": items, "commitments": commitments}


class AskRequest(BaseModel):
    question: str


def _score(transcript: str, terms: list[str]) -> int:
    t = transcript or ""
    return sum(t.count(term) for term in terms)


def _question_terms(q: str) -> list[str]:
    # Simple keywords: ASCII words/numbers + 2-grams of CJK ideographs
    import re
    terms = set(re.findall(r"[A-Za-z0-9]{2,}", q))
    han = re.findall(r"[一-鿿]+", q)
    for seg in han:
        for i in range(len(seg) - 1):
            terms.add(seg[i:i + 2])
    return [t for t in terms if len(t) >= 2][:40]


@router.post("/ask", summary="Ask my recordings (search all recordings and answer with sources)")
async def ask(
    body: AskRequest,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    q = (body.question or "").strip()
    if not q:
        return {"answer": "", "sources": []}
    # This user's recordings that have a transcript
    recs = (await db.execute(
        select(Recording)
        .where(Recording.user_id == current_user.id, Recording.transcript.isnot(None))
        .order_by(desc(Recording.created_at))
        .limit(200)
    )).scalars().all()
    if not recs:
        return {"answer": _msg("no_recordings"), "sources": []}

    terms = _question_terms(q)
    # Keyword hits first, then most recent; take up to 12, each truncated
    scored = sorted(recs, key=lambda r: (_score(r.transcript, terms), r.created_at or 0), reverse=True)
    picked = [r for r in scored if _score(r.transcript, terms) > 0][:12]
    if not picked:
        picked = recs[:6]   # No hits: fall back to the most recent

    blocks, sources = [], []
    total = 0
    for i, r in enumerate(picked, 1):
        t = (r.transcript or "")[:1500]
        rec_time = r.recorded_at or r.created_at
        time_s = rec_time.isoformat() if rec_time else ""
        blocks.append(f"[{i}] 録音「{r.file_name}」（{time_s}）：\n{t}")
        sources.append({"n": i, "recording_id": r.id, "title": r.file_name, "time": time_s})
        total += len(t)
        if total > 12000:
            break
    context = "\n\n".join(blocks)
    lang_name = LANGUAGE_NAMES.get(settings.NOTES_LANGUAGE, settings.NOTES_LANGUAGE)
    prompt = (
        "あなたはユーザーの録音アシスタントです。以下はユーザーの複数の録音内容です（それぞれ先頭に番号 [n] があります）。"
        "これらの内容に基づいて、ユーザーの質問に簡潔かつ正確に答えてください。"
        "引用した文の後には必ず [n] の形で出典番号を付けてください。複数の録音が関係する場合はすべて付けてください。"
        "録音の中に関連する情報がなければ、「録音の中に関連する内容は見つかりませんでした」とそのまま伝え、推測で作らないでください。\n"
        f"出力の言語：{lang_name}\n\n"
        f"録音内容：\n{context}\n\n質問：{q}\n\n回答："
    )
    answer = await ai_service.analyze_freeform(prompt, max_tokens=800)
    # Return only the sources actually cited in the answer
    used = [s for s in sources if f"[{s['n']}]" in (answer or "")] or sources[:3]
    return {"answer": answer or _msg("unavailable"), "sources": used}


class TodoToggle(BaseModel):
    key: str
    done: bool


@router.post("/todos/toggle", summary="Check / uncheck a todo")
async def toggle_todo(
    body: TodoToggle,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    row = (await db.execute(
        select(TodoState).where(
            TodoState.user_id == current_user.id, TodoState.todo_key == body.key
        )
    )).scalar_one_or_none()
    if row:
        row.done = body.done
    else:
        db.add(TodoState(user_id=current_user.id, todo_key=body.key, done=body.done))
    await db.commit()
    return {"ok": True}


@router.get("/portrait", summary="User portrait (from recent recordings)")
async def portrait(
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    analyses = await _user_analyses(db, current_user.id, limit=30)
    if not analyses:
        return {"portrait": None, "based_on": 0}

    # Collect recent summaries and tags
    summaries = []
    all_tags: dict[str, int] = {}
    for a in analyses:
        if a.summary:
            summaries.append(a.summary)
        for t in (a.tags or []):
            if isinstance(t, str):
                all_tags[t] = all_tags.get(t, 0) + 1
    top_tags = [k for k, _ in sorted(all_tags.items(), key=lambda kv: kv[1], reverse=True)[:15]]

    joined = "\n".join(f"- {s}" for s in summaries[:30])
    lang_name = LANGUAGE_NAMES.get(settings.NOTES_LANGUAGE, settings.NOTES_LANGUAGE)
    prompt = (
        "あなたはユーザーの個人アシスタントです。以下はユーザー本人の最近の録音の要約です。"
        "ユーザーに直接語りかける二人称で書いてください（「彼」「彼女」「このユーザー」などの三人称は使わないでください）。"
        "最近の関心事、役割や立場、予定や仕事の傾向を、アシスタントが本人に伝える自然な人物像として描いてください。"
        "箇条書きにせず、ひとつながりの文章で、日本語なら 150 字程度、他の言語でも同じくらいの短さにしてください。"
        "例：「最近は主に……を進めていますね。」\n"
        f"出力の言語：{lang_name}\n\n"
        f"最近の録音の要約：\n{joined}"
    )
    try:
        result = await ai_service.analyze_freeform(prompt)
    except Exception as e:
        logger.error(f"portrait gen failed: {e}")
        result = None

    return {
        "portrait": result,
        "top_tags": top_tags,
        "based_on": len(analyses),
    }
