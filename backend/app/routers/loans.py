from typing import Annotated

from fastapi import APIRouter, Depends, Path, Query, status
from sqlalchemy.orm import Session

from ..core.database import get_db
from ..core.dependencies import require_roles
from ..models.loan import LoanStatus
from ..models.user import User, UserRole
from ..schemas.history import HistoryRead, StatusChangeRequest
from ..schemas.loan import LoanCreate, LoanDetail, LoanListResponse
from ..services.loan_service import (
    change_loan_status,
    create_loan,
    get_loan_detail,
    list_applicant_loans,
    list_loan_history,
    list_staff_loans,
    pay_loan,
    resubmit_loan,
)

router = APIRouter(prefix="/loans", tags=["loans"])

CurrentApplicant = Annotated[User, Depends(require_roles(UserRole.APPLICANT))]
CurrentLoanViewer = Annotated[
    User,
    Depends(require_roles(UserRole.APPLICANT, UserRole.OFFICER, UserRole.MANAGER)),
]
CurrentTransitionUser = Annotated[
    User,
    Depends(require_roles(UserRole.APPLICANT, UserRole.OFFICER, UserRole.MANAGER)),
]
CurrentManager = Annotated[User, Depends(require_roles(UserRole.MANAGER))]
DatabaseSession = Annotated[Session, Depends(get_db)]
LoanId = Annotated[int, Path(gt=0)]


@router.post("", response_model=LoanDetail, status_code=status.HTTP_201_CREATED)
def create(
    payload: LoanCreate,
    current_user: CurrentApplicant,
    db: DatabaseSession,
) -> LoanDetail:
    return create_loan(db, current_user, payload)


@router.get("/mine", response_model=list[LoanDetail])
def mine(
    current_user: CurrentApplicant,
    db: DatabaseSession,
) -> list[LoanDetail]:
    return list_applicant_loans(db, current_user)


@router.get("/{loan_id}", response_model=LoanDetail)
def detail(
    loan_id: LoanId,
    current_user: CurrentLoanViewer,
    db: DatabaseSession,
) -> LoanDetail:
    return get_loan_detail(db, loan_id, current_user)


@router.patch("/{loan_id}", response_model=LoanDetail)
def update_and_resubmit(
    loan_id: LoanId,
    payload: LoanCreate,
    current_user: CurrentApplicant,
    db: DatabaseSession,
) -> LoanDetail:
    return resubmit_loan(db, loan_id, current_user, payload)


@router.patch("/{loan_id}/status", response_model=LoanDetail)
def change_status(
    loan_id: LoanId,
    payload: StatusChangeRequest,
    current_user: CurrentTransitionUser,
    db: DatabaseSession,
) -> LoanDetail:
    return change_loan_status(db, loan_id, current_user, payload)


@router.post("/{loan_id}/pay", response_model=LoanDetail)
def pay(
    loan_id: LoanId,
    current_user: CurrentManager,
    db: DatabaseSession,
) -> LoanDetail:
    return pay_loan(db, loan_id, current_user)


@router.get("/{loan_id}/history", response_model=list[HistoryRead])
def history(
    loan_id: LoanId,
    current_user: CurrentLoanViewer,
    db: DatabaseSession,
) -> list[HistoryRead]:
    return list_loan_history(db, loan_id, current_user)
