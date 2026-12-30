
from datetime import datetime

from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy.orm import Session

from app.database import get_db
from app.models import User, SubAdminRegistrationRequest
from app.schemas.subadmin import (
    SubAdminRegistrationCreate,
    RegistrationReview,
    RegistrationRequestResponse,
    SubAdminResponse,
    SubAdminStatusUpdate,
    SubAdminPasswordReset
)
from app.security import hash_password, get_current_main_admin


router = APIRouter(prefix="/subadmins", tags=["Sub-admin Management"])


# 1. Public Registration Request
@router.post(
    "/register",
    response_model=RegistrationRequestResponse,
    status_code=201
)
def register_subadmin(
        data: SubAdminRegistrationCreate,
        db: Session = Depends(get_db)
):
    username = data.username.strip().lower()

    existing_user = db.query(User).filter(
        User.username == username
    ).first()

    if existing_user:
        raise HTTPException(409, "Username already exists")

    existing_request = db.query(SubAdminRegistrationRequest).filter(
        SubAdminRegistrationRequest.username == username
    ).first()

    if existing_request:
        raise HTTPException(
            409,
            "Registration request already exists for this username"
        )

    request = SubAdminRegistrationRequest(
        name=data.name.strip(),
        username=username,
        password_hash=hash_password(data.password),
        status="PENDING"
    )

    db.add(request)
    db.commit()
    db.refresh(request)

    return request


# 2. View All Registration Requests
@router.get(
    "/requests",
    response_model=list[RegistrationRequestResponse]
)
def get_registration_requests(
        status: str = "PENDING",
        db: Session = Depends(get_db),
        admin: User = Depends(get_current_main_admin)
):
    if status not in ["PENDING", "APPROVED", "REJECTED"]:
        raise HTTPException(400, "Invalid request status")

    return db.query(SubAdminRegistrationRequest).filter(
        SubAdminRegistrationRequest.status == status
    ).order_by(
        SubAdminRegistrationRequest.created_at.desc()
    ).all()


# 3. Approve Registration Request
@router.patch(
    "/requests/{request_id}/approve",
    response_model=SubAdminResponse
)
def approve_subadmin(
        request_id: int,
        db: Session = Depends(get_db),
        admin: User = Depends(get_current_main_admin)
):
    request = db.query(SubAdminRegistrationRequest).filter(
        SubAdminRegistrationRequest.id == request_id
    ).with_for_update().first()

    if not request:
        raise HTTPException(404, "Registration request not found")

    if request.status != "PENDING":
        raise HTTPException(400, "Request has already been reviewed")

    active_count = db.query(User).filter(
        User.role == "SUB_ADMIN",
        User.is_active.is_(True)
    ).count()

    if active_count >= 5:
        raise HTTPException(
            400,
            "Maximum 5 active Sub-admins are allowed"
        )

    duplicate = db.query(User).filter(
        User.username == request.username
    ).first()

    if duplicate:
        raise HTTPException(409, "Username already exists")

    new_user = User(
        name=request.name,
        username=request.username,
        password_hash=request.password_hash,
        role="SUB_ADMIN",
        is_active=True
    )

    db.add(new_user)

    request.status = "APPROVED"
    request.reviewed_by = admin.id
    request.reviewed_at = datetime.utcnow()
    request.rejection_reason = None

    db.commit()
    db.refresh(new_user)

    return new_user


# 4. Reject Registration Request
@router.patch(
    "/requests/{request_id}/reject",
    response_model=RegistrationRequestResponse
)
def reject_subadmin(
        request_id: int,
        data: RegistrationReview,
        db: Session = Depends(get_db),
        admin: User = Depends(get_current_main_admin)
):
    request = db.query(SubAdminRegistrationRequest).filter(
        SubAdminRegistrationRequest.id == request_id
    ).first()

    if not request:
        raise HTTPException(404, "Registration request not found")

    if request.status != "PENDING":
        raise HTTPException(400, "Request has already been reviewed")

    request.status = "REJECTED"
    request.reviewed_by = admin.id
    request.reviewed_at = datetime.utcnow()
    request.rejection_reason = data.rejection_reason

    db.commit()
    db.refresh(request)

    return request


# 5. View All Approved Sub-admins
@router.get(
    "/",
    response_model=list[SubAdminResponse]
)
def get_subadmins(
        include_inactive: bool = False,
        db: Session = Depends(get_db),
        admin: User = Depends(get_current_main_admin)
):
    query = db.query(User).filter(User.role == "SUB_ADMIN")

    if not include_inactive:
        query = query.filter(User.is_active.is_(True))

    return query.order_by(User.id.desc()).all()


# 6. Activate / Deactivate Sub-admin
@router.patch(
    "/{user_id}/status",
    response_model=SubAdminResponse
)
def update_subadmin_status(
        user_id: int,
        data: SubAdminStatusUpdate,
        db: Session = Depends(get_db),
        admin: User = Depends(get_current_main_admin)
):
    subadmin = db.query(User).filter(
        User.id == user_id,
        User.role == "SUB_ADMIN"
    ).first()

    if not subadmin:
        raise HTTPException(404, "Sub-admin not found")

    if data.is_active and not subadmin.is_active:
        active_count = db.query(User).filter(
            User.role == "SUB_ADMIN",
            User.is_active.is_(True)
        ).count()

        if active_count >= 5:
            raise HTTPException(
                400,
                "Maximum 5 active Sub-admins are allowed"
            )

    subadmin.is_active = data.is_active

    db.commit()
    db.refresh(subadmin)

    return subadmin


# 7. Reset a Sub-admin's Forgotten Password
@router.patch(
    "/{user_id}/reset-password",
    response_model=SubAdminResponse
)
def reset_subadmin_password(
        user_id: int,
        data: SubAdminPasswordReset,
        db: Session = Depends(get_db),
        admin: User = Depends(get_current_main_admin)
):
    subadmin = db.query(User).filter(
        User.id == user_id,
        User.role == "SUB_ADMIN"
    ).first()

    if not subadmin:
        raise HTTPException(404, "Sub-admin not found")

    subadmin.password_hash = hash_password(data.new_password)
    db.commit()
    db.refresh(subadmin)

    return subadmin
