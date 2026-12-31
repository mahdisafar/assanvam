from fastapi import HTTPException, status

from ..core.database import utc_now
from ..models.loan import LoanRequest, LoanStatus
from ..models.status_history import StatusHistory
from ..models.user import User, UserRole


OFFICER_AUTO_APPROVAL_LIMIT = 10_000_000


def resolve_transition(
    role: UserRole,
    current_status: LoanStatus,
    requested_status: LoanStatus,
    amount: int,
    note: str | None,
) -> LoanStatus:
    def require_note() -> None:
        if not note or not note.strip():
            raise HTTPException(
                status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
                detail="برای این تغییر وضعیت، وارد کردن یادداشت الزامی است.",
            )

    if role is UserRole.APPLICANT:
        if current_status is LoanStatus.NEEDS_FIX and requested_status is LoanStatus.SUBMITTED:
            return LoanStatus.SUBMITTED

    elif role is UserRole.OFFICER:
        if current_status in {LoanStatus.SUBMITTED, LoanStatus.AUTO_ESCALATED} and requested_status is LoanStatus.UNDER_REVIEW:
            return LoanStatus.UNDER_REVIEW
        if current_status is LoanStatus.UNDER_REVIEW:
            if requested_status in {LoanStatus.NEEDS_FIX, LoanStatus.REJECTED}:
                require_note()
                return requested_status
            if requested_status is LoanStatus.OFFICER_APPROVED:
                if amount <= OFFICER_AUTO_APPROVAL_LIMIT:
                    return LoanStatus.APPROVED
                return LoanStatus.OFFICER_APPROVED

    elif role is UserRole.MANAGER:
        if current_status is LoanStatus.OFFICER_APPROVED and requested_status in {
            LoanStatus.APPROVED,
            LoanStatus.REJECTED,
        }:
            if requested_status is LoanStatus.REJECTED:
                require_note()
            return requested_status

    raise HTTPException(
        status_code=status.HTTP_409_CONFLICT,
        detail="این تغییر وضعیت برای نقش و وضعیت فعلی درخواست مجاز نیست.",
    )


def record_transition(
    loan_request: LoanRequest,
    new_status: LoanStatus,
    actor: User | None,
    note: str | None,
) -> None:
    old_status = loan_request.status
    if old_status is new_status:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="درخواست از قبل در همین وضعیت قرار دارد.",
        )

    now = utc_now()
    loan_request.status = new_status
    loan_request.updated_at = now
    loan_request.rejection_reason = (
        note.strip()
        if new_status in {LoanStatus.NEEDS_FIX, LoanStatus.REJECTED} and note
        else None
    )
    loan_request.history.append(
        StatusHistory(
            old_status=old_status,
            new_status=new_status,
            note=note.strip() if note else None,
            changed_by=actor.id if actor is not None else None,
            created_at=now,
        )
    )
