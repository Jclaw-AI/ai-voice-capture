"""
Legal documents (privacy policy, terms of service). Publicly readable; editable by admins.
"""
from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.database import get_db, AsyncSessionLocal
from app.middleware.auth import get_current_admin
from app.models.user import User
from app.models.legal_doc import LegalDoc

router = APIRouter(prefix="/legal", tags=["Legal"])


DEFAULT_DOCS = {
    "privacy": {
        "title": "プライバシーポリシー",
        "content": """> Note: This is a template. The operator of this server must review and edit it before use.

# AI Voice Capture プライバシーポリシー

> 最終更新日：YYYY-MM-DD（運営者が記入してください）

本サービスの運営者（以下「運営者」）は、AI Voice Capture（以下「本サービス」）における利用者の情報の取り扱いを以下のとおり定めます。

## 1. 取得する情報
- **録音データ**：利用者が本サービスにアップロードした音声ファイル
- **生成データ**：文字起こしテキスト、AI による要約・タグ・ToDo・リマインドなど
- **アカウント情報**：メールアドレス、ユーザー名
- **端末情報**：利用者が登録した録音端末の識別子や状態などの情報

## 2. 利用目的
取得した情報は、本サービスの提供（文字起こし、分析、検索、表示）および運用・保守のためにのみ利用します。

## 3. 外部 AI サービスへの送信
文字起こしや分析のため、録音データやテキストを、運営者が設定した外部の AI サービス（音声認識・言語モデル等）に送信することがあります。送信先でのデータの取り扱いは、各サービスの規約・ポリシーに従います。送信先：（運営者が記入してください）

## 4. ローカルモード
ローカルモードでは、録音ファイルは利用者の端末に保存されます。分析を行う場合、録音は分析のために一時的に本サービスのサーバーおよび外部 AI サービスへ送信されます。

## 5. 声紋情報
- 利用者が話者に名前を付けたとき、その話者の音声から声紋の特徴量を作成し、利用者のアカウントに保存します。
- 声紋情報は、同じアカウント内の録音で話者を自動で推定するためにのみ利用します。
- 声紋情報は利用者がいつでも削除できます。アカウントを削除した場合も削除されます。

## 6. 録音される方の同意
他者の音声を録音・アップロードする場合や、他者に話者名を付ける場合、その方の同意を得ることは利用者の責任です。録音に関する法令は地域によって異なりますので、利用者ご自身で確認してください。

## 7. 保存と削除
利用者は本サービス上で録音を削除できます。削除した録音と関連する生成データは本サービスのデータベースから削除されます。保存期間やバックアップの扱い：（運営者が記入してください）

## 8. 安全管理
運営者は、情報の漏えい・滅失・毀損を防ぐため、適切な安全管理措置を講じるよう努めます。

## 9. お問い合わせ
本ポリシーに関するお問い合わせ先：（運営者が記入してください）
""",
    },
    "terms": {
        "title": "利用規約",
        "content": """> Note: This is a template. The operator of this server must review and edit it before use.

# AI Voice Capture 利用規約

> 最終更新日：YYYY-MM-DD（運営者が記入してください）

本規約は、本サービスの運営者（以下「運営者」）が提供する AI Voice Capture（以下「本サービス」）の利用条件を定めるものです。利用者は本規約に同意のうえ本サービスを利用するものとします。

## 1. サービス内容
本サービスは、録音データのアップロード、文字起こし、AI による内容の分析などの機能を提供します。

## 2. アカウント
利用者は自身のアカウントとログイン情報を適切に管理し、アカウントでの行為に責任を負います。

## 3. 録音と同意
- 録音内容が適法であること、および録音される方から必要な同意を得ることは、利用者の責任です。
- 利用者は、録音に関して自身が所在する地域の法令を遵守するものとします。

## 4. 禁止事項
法令に違反する行為、他者のプライバシーや権利を侵害する行為、本サービスの運営を妨げる行為を禁止します。

## 5. コンテンツの権利
利用者がアップロードした内容の権利は利用者に帰属します。運営者は本サービスの提供に必要な範囲でのみこれを取り扱います。

## 6. 免責
AI による文字起こし・分析結果には誤りが含まれることがあります。結果は参考情報であり、その正確性を保証するものではありません。

## 7. サービスの変更・終了
運営者は、本サービスの内容を変更し、または提供を終了することがあります。

## 8. 規約の変更
運営者は本規約を変更することがあります。変更後の規約は本サービス上に掲示した時点から効力を生じます。
""",
    },
}


async def seed_legal_docs():
    """Seed default documents on startup (insert only if missing; never overwrite admin edits)."""
    async with AsyncSessionLocal() as db:
        for slug, d in DEFAULT_DOCS.items():
            exists = (await db.execute(select(LegalDoc).where(LegalDoc.slug == slug))).scalar_one_or_none()
            if not exists:
                db.add(LegalDoc(slug=slug, title=d["title"], content=d["content"]))
        await db.commit()


class DocOut(BaseModel):
    slug: str
    title: str
    content: str
    updated_at: str | None = None


@router.get("", summary="List documents")
async def list_docs(db: AsyncSession = Depends(get_db)):
    rows = (await db.execute(select(LegalDoc))).scalars().all()
    return [
        {"slug": r.slug, "title": r.title,
         "updated_at": r.updated_at.isoformat() if r.updated_at else None}
        for r in rows
    ]


@router.get("/{slug}", summary="Get a document (public)")
async def get_doc(slug: str, db: AsyncSession = Depends(get_db)):
    r = (await db.execute(select(LegalDoc).where(LegalDoc.slug == slug))).scalar_one_or_none()
    if not r:
        raise HTTPException(status_code=404, detail="Document not found")
    return {"slug": r.slug, "title": r.title, "content": r.content,
            "updated_at": r.updated_at.isoformat() if r.updated_at else None}


class DocUpdate(BaseModel):
    title: str | None = None
    content: str


@router.put("/{slug}", summary="Edit a document (admin)")
async def update_doc(
    slug: str,
    body: DocUpdate,
    _: User = Depends(get_current_admin),
    db: AsyncSession = Depends(get_db),
):
    r = (await db.execute(select(LegalDoc).where(LegalDoc.slug == slug))).scalar_one_or_none()
    if not r:
        r = LegalDoc(slug=slug, title=body.title or slug, content=body.content)
        db.add(r)
    else:
        if body.title is not None:
            r.title = body.title
        r.content = body.content
    await db.commit()
    return {"ok": True}
