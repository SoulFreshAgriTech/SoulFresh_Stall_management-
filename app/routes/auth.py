
from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy.orm import Session

from app.database import get_db
from app.models import User
from app.schemas.auth import (
    LoginRequest,
    LoginResponse,
    CurrentUserResponse,
    ChangePasswordRequest
)
from app.security import (
    hash_password,
    verify_password,
    create_access_token,
    get_current_user,
    JWT_EXPIRE_MINUTES
)


router = APIRouter(prefix="/auth", tags=["Authentication"])


def login_response(user: User) -> LoginResponse:
    return LoginResponse(
        access_token=create_access_token(user),
        token_type="bearer",
        expires_in=JWT_EXPIRE_MINUTES * 60,
        user_id=user.id,
        name=user.name,
        username=user.username,
        role=user.role
    )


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

    return login_response(user)


# 2. Get Current Logged-in User
@router.get("/me", response_model=CurrentUserResponse)
def get_my_profile(
        current_user: User = Depends(get_current_user)
):

    return current_user


# 3. Change Own Password (Main Admin and Sub Admin)
# Returns a new token; every older token of this user stops working.
@router.post("/change-password", response_model=LoginResponse)
def change_password(
        data: ChangePasswordRequest,
        db: Session = Depends(get_db),
        current_user: User = Depends(get_current_user)
):
    if not verify_password(data.current_password, current_user.password_hash):
        raise HTTPException(400, "Current password is incorrect")

    if data.new_password == data.current_password:
        raise HTTPException(
            400,
            "New password must be different from the current password"
        )

    current_user.password_hash = hash_password(data.new_password)
    db.commit()
    db.refresh(current_user)

    return login_response(current_user)
