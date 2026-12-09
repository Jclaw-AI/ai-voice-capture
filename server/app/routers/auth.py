from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy import select
from datetime import timedelta
from app.core.database import get_db
from app.core.security import verify_password, get_password_hash, create_access_token
from app.core.config import settings
from app.models.user import User
from app.schemas.user import UserCreate, UserLogin, Token, UserOut, ProfileUpdate, PasswordChange
from app.middleware.auth import get_current_user

router = APIRouter(prefix="/auth", tags=["Auth"])


@router.post("/register", response_model=Token, summary="Register a user")
async def register(user_in: UserCreate, db: AsyncSession = Depends(get_db)):
    # Check existing
    result = await db.execute(select(User).where(User.email == user_in.email))
    if result.scalar_one_or_none():
        raise HTTPException(status_code=400, detail="Email already registered")

    result = await db.execute(select(User).where(User.username == user_in.username))
    if result.scalar_one_or_none():
        raise HTTPException(status_code=400, detail="Username already taken")

    # The first account on a fresh server becomes the admin; after that, sign-up can be closed.
    has_users = (await db.execute(select(User.id).limit(1))).scalar_one_or_none() is not None
    if has_users and not settings.ALLOW_REGISTRATION:
        raise HTTPException(status_code=403, detail="Registration is disabled")

    user = User(
        email=user_in.email,
        username=user_in.username,
        hashed_password=get_password_hash(user_in.password),
        is_admin=not has_users,
    )
    db.add(user)
    await db.commit()
    await db.refresh(user)

    access_token = create_access_token(
        data={"sub": user.id},
        expires_delta=timedelta(minutes=settings.ACCESS_TOKEN_EXPIRE_MINUTES),
    )
    return Token(access_token=access_token, user=UserOut.model_validate(user))


@router.post("/login", response_model=Token, summary="Log in")
async def login(user_in: UserLogin, db: AsyncSession = Depends(get_db)):
    result = await db.execute(select(User).where(User.email == user_in.email))
    user = result.scalar_one_or_none()
    if not user or not verify_password(user_in.password, user.hashed_password):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Incorrect email or password",
        )

    access_token = create_access_token(
        data={"sub": user.id},
        expires_delta=timedelta(minutes=settings.ACCESS_TOKEN_EXPIRE_MINUTES),
    )
    return Token(access_token=access_token, user=UserOut.model_validate(user))


@router.get("/me", response_model=UserOut, summary="Get current user")
async def get_me(current_user: User = Depends(get_current_user)):
    return current_user


@router.patch("/me", response_model=UserOut, summary="Update profile")
async def update_me(
    body: ProfileUpdate,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    if body.username is not None:
        name = body.username.strip()
        if not name:
            raise HTTPException(status_code=400, detail="Username must not be empty")
        # Username must be unique
        result = await db.execute(
            select(User).where(User.username == name, User.id != current_user.id)
        )
        if result.scalar_one_or_none():
            raise HTTPException(status_code=400, detail="Username is already taken")
        current_user.username = name
    await db.commit()
    await db.refresh(current_user)
    return current_user


@router.post("/change-password", summary="Change password")
async def change_password(
    body: PasswordChange,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    if not verify_password(body.old_password, current_user.hashed_password):
        raise HTTPException(status_code=400, detail="Current password is incorrect")
    if len(body.new_password) < 6:
        raise HTTPException(status_code=400, detail="New password must be at least 6 characters")
    current_user.hashed_password = get_password_hash(body.new_password)
    await db.commit()
    return {"ok": True}


@router.post("/device-token", summary="Issue a long-lived token for an external device adapter")
async def issue_device_token(
    name: str = "device",
    current_user: User = Depends(get_current_user),
):
    """
    Returns a bearer token that a recorder adapter (a script, a NAS job, your own firmware)
    can use to call POST /api/v1/ingest. It acts as the current user, so keep it secret.
    """
    token = create_access_token(
        data={"sub": current_user.id, "kind": "device", "name": name[:64]},
        expires_delta=timedelta(days=settings.DEVICE_TOKEN_EXPIRE_DAYS),
    )
    return {"access_token": token, "token_type": "bearer", "expires_in_days": settings.DEVICE_TOKEN_EXPIRE_DAYS}
