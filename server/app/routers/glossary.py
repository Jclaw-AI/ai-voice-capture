from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession
from pydantic import BaseModel
from typing import List

from app.core.database import get_db
from app.middleware.auth import get_current_user
from app.models.user import User
from app.models.glossary import GlossaryTerm

router = APIRouter(prefix="/glossary", tags=["Glossary"])


class TermIn(BaseModel):
    wrong: str
    right: str


class TermOut(BaseModel):
    id: str
    wrong: str
    right: str

    class Config:
        from_attributes = True


@router.get("", response_model=List[TermOut], summary="List my glossary")
async def list_terms(current_user: User = Depends(get_current_user), db: AsyncSession = Depends(get_db)):
    res = await db.execute(
        select(GlossaryTerm).where(GlossaryTerm.user_id == current_user.id).order_by(GlossaryTerm.created_at)
    )
    return res.scalars().all()


@router.post("", response_model=TermOut, summary="Add a term")
async def add_term(body: TermIn, current_user: User = Depends(get_current_user), db: AsyncSession = Depends(get_db)):
    wrong, right = (body.wrong or "").strip(), (body.right or "").strip()
    if not wrong or not right:
        raise HTTPException(status_code=400, detail="wrong/right required")
    term = GlossaryTerm(user_id=current_user.id, wrong=wrong, right=right)
    db.add(term)
    await db.commit()
    await db.refresh(term)
    return term


@router.delete("/{term_id}", summary="Delete a term")
async def delete_term(term_id: str, current_user: User = Depends(get_current_user), db: AsyncSession = Depends(get_db)):
    res = await db.execute(
        select(GlossaryTerm).where(GlossaryTerm.id == term_id, GlossaryTerm.user_id == current_user.id)
    )
    term = res.scalar_one_or_none()
    if not term:
        raise HTTPException(status_code=404, detail="Not found")
    await db.delete(term)
    await db.commit()
    return {"ok": True}
