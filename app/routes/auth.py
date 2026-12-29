
from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy.orm import Session

from app.database import get_db
from app.models import User
from app.schemas.auth import LoginRequest, LoginResponse, CurrentUserResponse
from app.security import (
    verify_password,
    create_access_token,
    get_current_user,
    JWT_EXPIRE_MINUTES
)


router = APIRouter(prefix="/auth", tags=["Authentication"])


# 1. Login API
@router.post("/login", response_model=LoginResponse)
def login(
        data: LoginRequest,
        db: Session = Depends(get_db)
):

    username = data.username.strip().lower()

    user = db.query(User).filter(
        User.username == username
    ).first()

    if not user or not verify_password(
            data.password,
            user.password_hash
    ):
        raise HTTPException(
            status_code=401,
            detail="Incorrect username or password"
        )

    if not user.is_active:
        raise HTTPException(
            status_code=403,
            detail="Your account is inactive"
        )

    if user.role not in ["MAIN_ADMIN", "SUB_ADMIN"]:
        raise HTTPException(
            status_code=403,
            detail="Invalid user role"
        )

    access_token = create_access_token(user)

    return LoginResponse(
        access_token=access_token,
        token_type="bearer",
        expires_in=JWT_EXPIRE_MINUTES * 60,
        user_id=user.id,
        name=user.name,
        username=user.username,
        role=user.role
    )


# 2. Get Current Logged-in User
@router.get("/me", response_model=CurrentUserResponse)
def get_my_profile(
        current_user: User = Depends(get_current_user)
):

    return current_user
