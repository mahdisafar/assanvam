from typing import Annotated

from fastapi import APIRouter, Depends, Query
from sqlalchemy.orm import Session

from ..core.database import get_db
from ..core.dependencies import require_roles
from ..models.loan import LoanStatus
from ..models.user import User, UserRole
from ..schemas.loan import LoanListResponse
from ..services.loan_service import list_staff_loans

router = APIRouter(prefix="/officer", tags=["officer"])


@router.get("/loans", response_model=LoanListResponse)
def list_loans(
    db: Annotated[Session, Depends(get_db)],
    current_user: Annotated[
        User,
        Depends(require_roles(UserRole.OFFICER, UserRole.MANAGER)),
    ],
    status_filter: Annotated[LoanStatus | None, Query(alias="status")] = None,
    loan_id: Annotated[int | None, Query(gt=0)] = None,
    page: Annotated[int, Query(ge=1)] = 1,
    page_size: Annotated[int, Query(ge=1, le=100)] = 20,
) -> LoanListResponse:
    return list_staff_loans(
        db,
        status_filter=status_filter,
        loan_id=loan_id,
        page=page,
        page_size=page_size,
    )
