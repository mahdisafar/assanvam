from typing import Annotated

from fastapi import APIRouter, Depends
from sqlalchemy.orm import Session

from ..core.database import get_db
from ..core.dependencies import require_roles
from ..models.user import User, UserRole
from ..schemas.reporter import ReporterSummary
from ..services.loan_service import get_reporter_summary

router = APIRouter(prefix="/reporter", tags=["reporter"])


@router.get("/summary", response_model=ReporterSummary)
def summary(
    current_user: Annotated[User, Depends(require_roles(UserRole.REPORTER))],
    db: Annotated[Session, Depends(get_db)],
) -> ReporterSummary:
    summary_data = get_reporter_summary(db)
    return ReporterSummary.model_validate(summary_data)
