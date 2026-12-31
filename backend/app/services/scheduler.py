import logging
from datetime import datetime, timedelta

from sqlalchemy import select
from sqlalchemy.exc import SQLAlchemyError
from sqlalchemy.orm import Session

from ..core.database import SessionLocal, utc_now
from ..models.loan import LoanRequest, LoanStatus
from ..models.status_history import StatusHistory

logger = logging.getLogger(__name__)

ESCALATION_AGE = timedelta(hours=72)
BATCH_SIZE = 100


def escalate_overdue_loans(db: Session, *, now: datetime | None = None) -> int:
    """Escalate overdue submissions using a caller-owned session."""
    escalated_total = 0
    while True:
        with db.begin():
            batch_time = now or utc_now()
            cutoff = batch_time - ESCALATION_AGE
            statement = (
                select(LoanRequest)
                .where(
                    LoanRequest.status == LoanStatus.SUBMITTED,
                    LoanRequest.updated_at < cutoff,
                )
                .order_by(LoanRequest.id)
                .limit(BATCH_SIZE)
                .with_for_update()
            )
            overdue_loans = db.scalars(statement).all()
            if not overdue_loans:
                break

            for loan_request in overdue_loans:
                loan_request.status = LoanStatus.AUTO_ESCALATED
                loan_request.updated_at = batch_time
                loan_request.history.append(
                    StatusHistory(
                        old_status=LoanStatus.SUBMITTED,
                        new_status=LoanStatus.AUTO_ESCALATED,
                        note="ارجاع خودکار به دلیل گذشت بیش از ۷۲ ساعت از ثبت درخواست",
                        changed_by=None,
                        created_at=batch_time,
                    )
                )
            escalated_total += len(overdue_loans)

    return escalated_total


def auto_escalate_overdue_loans() -> None:
    """Run the hourly job and keep scheduler failures out of application flow."""
    escalated_total = 0
    try:
        with SessionLocal() as db:
            escalated_total = escalate_overdue_loans(db)
    except SQLAlchemyError:
        logger.error("Hourly loan auto-escalation failed.")

    if escalated_total:
        logger.info("Automatically escalated %d overdue loan request(s).", escalated_total)
