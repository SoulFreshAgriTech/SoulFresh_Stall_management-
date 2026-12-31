#
# import hashlib
# import secrets
# import hmac
#
# from fastapi import Depends, HTTPException
# from fastapi.security import HTTPBasic, HTTPBasicCredentials
# from sqlalchemy.orm import Session
#
# from app.database import get_db
# from app.models import User
#
#
# security = HTTPBasic()
# ITERATIONS = 310000
#
#
# def hash_password(password: str) -> str:
#     salt = secrets.token_hex(16)
#
#     hashed = hashlib.pbkdf2_hmac(
#         "sha256",
#         password.encode(),
#         salt.encode(),
#         ITERATIONS
#     ).hex()
#
#     return f"pbkdf2_sha256${ITERATIONS}${salt}${hashed}"
#
#
# def verify_password(password: str, stored_hash: str) -> bool:
#     try:
#         algorithm, iterations, salt, original_hash = stored_hash.split("$")
#
#         if algorithm != "pbkdf2_sha256":
#             return False
#
#         new_hash = hashlib.pbkdf2_hmac(
#             "sha256",
#             password.encode(),
#             salt.encode(),
#             int(iterations)
#         ).hex()
#
#         return hmac.compare_digest(new_hash, original_hash)
#
#     except (ValueError, TypeError):
#         return False
#
#
# def get_current_main_admin(
#         credentials: HTTPBasicCredentials = Depends(security),
#         db: Session = Depends(get_db)
# ):
#     user = db.query(User).filter(
#         User.username == credentials.username.strip().lower()
#     ).first()
#
#     if (
#             not user
#             or not user.is_active
#             or user.role != "MAIN_ADMIN"
#             or not verify_password(credentials.password, user.password_hash)
#     ):
#         raise HTTPException(
#             status_code=401,
#             detail="Invalid Main Admin credentials",
#             headers={"WWW-Authenticate": "Basic"}
#         )
#
#     return user


import os
import hashlib
import secrets
import hmac
from datetime import datetime, timedelta, timezone

import jwt
from dotenv import load_dotenv
from fastapi import Depends, HTTPException, status
from fastapi.security import HTTPBearer, HTTPAuthorizationCredentials
from sqlalchemy.orm import Session

from app.database import get_db
from app.models import User


load_dotenv()

JWT_SECRET_KEY = os.getenv("JWT_SECRET_KEY")
JWT_ALGORITHM = os.getenv("JWT_ALGORITHM", "HS256")
JWT_EXPIRE_MINUTES = int(
    os.getenv("JWT_ACCESS_TOKEN_EXPIRE_MINUTES", "60")
)

if not JWT_SECRET_KEY:
    raise RuntimeError("JWT_SECRET_KEY is missing from .env")


bearer_scheme = HTTPBearer()


# 1. Password Hashing
def hash_password(password: str) -> str:
    salt = secrets.token_hex(16)

    hashed = hashlib.pbkdf2_hmac(
        "sha256",
        password.encode(),
        salt.encode(),
        310000
    ).hex()

    return f"pbkdf2_sha256$310000${salt}${hashed}"


# 2. Password Verification
def verify_password(password: str, stored_hash: str) -> bool:
    try:
        algorithm, iterations, salt, original_hash = stored_hash.split("$")

        if algorithm != "pbkdf2_sha256":
            return False

        new_hash = hashlib.pbkdf2_hmac(
            "sha256",
            password.encode(),
            salt.encode(),
            int(iterations)
        ).hex()

        return hmac.compare_digest(new_hash, original_hash)

    except (ValueError, TypeError):
        return False


# Changes whenever the password changes, so old tokens stop working.
def password_fingerprint(user: User) -> str:
    return hmac.new(
        JWT_SECRET_KEY.encode(),
        user.password_hash.encode(),
        hashlib.sha256
    ).hexdigest()[:16]


# 3. Generate JWT Access Token
def create_access_token(user: User) -> str:

    now = datetime.now(timezone.utc)

    payload = {
        "sub": str(user.id),
        "role": user.role,
        "pwd": password_fingerprint(user),
        "iat": now,
        "exp": now + timedelta(minutes=JWT_EXPIRE_MINUTES)
    }

    return jwt.encode(
        payload,
        JWT_SECRET_KEY,
        algorithm=JWT_ALGORITHM
    )


# 4. Verify JWT and Get Logged-in User
def get_current_user(
        credentials: HTTPAuthorizationCredentials = Depends(bearer_scheme),
        db: Session = Depends(get_db)
):

    token = credentials.credentials

    try:
        payload = jwt.decode(
            token,
            JWT_SECRET_KEY,
            algorithms=[JWT_ALGORITHM]
        )

        user_id = int(payload.get("sub"))
        token_role = payload.get("role")
        token_password = str(payload.get("pwd", ""))

    except (jwt.InvalidTokenError, TypeError, ValueError):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid or expired access token",
            headers={"WWW-Authenticate": "Bearer"}
        )

    user = db.query(User).filter(User.id == user_id).first()

    if not user or not user.is_active:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="User account is inactive or not found",
            headers={"WWW-Authenticate": "Bearer"}
        )

    if user.role != token_role:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="User role has changed. Please login again."
        )

    if not hmac.compare_digest(
            token_password.encode(),
            password_fingerprint(user).encode()
    ):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Please login again",
            headers={"WWW-Authenticate": "Bearer"}
        )

    return user


# 5. Role Permission Checker
def require_roles(*allowed_roles):

    def role_checker(current_user: User = Depends(get_current_user)):

        if current_user.role not in allowed_roles:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="You do not have permission to access this resource"
            )

        return current_user

    return role_checker


# 6. Main Admin Dependency
def get_current_main_admin(
        current_user: User = Depends(get_current_user)
):

    if current_user.role != "MAIN_ADMIN":
        raise HTTPException(
            status_code=403,
            detail="Main Admin access required"
        )

    return current_user
