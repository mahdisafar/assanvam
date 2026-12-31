import calendar
from datetime import date

from fastapi import HTTPException, status
from sqlalchemy import case, func, select
from sqlalchemy.orm import Session, selectinload

from ..core.database import utc_now
from ..models.guarantor import Guarantor
from ..models.installment import Installment
from ..models.loan import LoanRequest, LoanStatus
from ..models.status_history import StatusHistory
from ..models.user import User, UserRole
from ..schemas.history import HistoryRead, StatusChangeRequest
from ..schemas.loan import LoanCreate, LoanDetail, LoanListResponse, InstallmentRead, GuarantorRead
from .transitions import record_transition, resolve_transition


def _detail_options():
    return (
        selectinload(LoanRequest.applicant),
        selectinload(LoanRequest.guarantors),
        selectinload(LoanRequest.installments),
        selectinload(LoanRequest.history).selectinload(StatusHistory.changed_by_user),
    )


def serialize_history(entry: StatusHistory) -> HistoryRead:
    changed_by_name = entry.changed_by_user.name if entry.changed_by_user is not None else None
    if entry.changed_by is None and changed_by_name is None:
        changed_by_name = "سیستم"
    return HistoryRead(
        id=entry.id,
        old_status=entry.old_status,
        new_status=entry.new_status,
        note=entry.note,
        changed_by=entry.changed_by,
        changed_by_name=changed_by_name,
        created_at=entry.created_at,
    )


def serialize_loan(loan_request: LoanRequest) -> LoanDetail:
    return LoanDetail(
        id=loan_request.id,
        applicant_id=loan_request.applicant_id,
        applicant_name=loan_request.applicant.name,
        amount=loan_request.amount,
        purpose=loan_request.purpose,
        months_count=loan_request.months_count,
        status=loan_request.status,
        rejection_reason=loan_request.rejection_reason,
        created_at=loan_request.created_at,
        updated_at=loan_request.updated_at,
        guarantors=[
            GuarantorRead.model_validate(guarantor, from_attributes=True)
            for guarantor in loan_request.guarantors
        ],
        installments=[
            InstallmentRead.model_validate(installment, from_attributes=True)
            for installment in loan_request.installments
        ],
        history=[serialize_history(entry) for entry in loan_request.history],
    )


def _get_accessible_loan(
    db: Session,
    loan_id: int,
    current_user: User,
    *,
    for_update: bool = False,
) -> LoanRequest:
    statement = (
        select(LoanRequest)
        .where(LoanRequest.id == loan_id)
        .options(*_detail_options())
    )
    if for_update:
        statement = statement.with_for_update()
    loan_request = db.scalar(statement)
    if loan_request is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="درخواست وام موردنظر پیدا نشد.",
        )
    if current_user.role is UserRole.APPLICANT and loan_request.applicant_id != current_user.id:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="شما فقط به درخواست‌های خود دسترسی دارید.",
        )
    return loan_request


def _validate_credit_limit(db: Session, applicant: User, amount: int) -> User:
    locked_applicant = db.scalar(
        select(User).where(User.id == applicant.id).with_for_update()
    )
    if locked_applicant is None or not locked_applicant.is_active:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="حساب کاربری شما غیرفعال است.",
        )
    credit_limit = max(locked_applicant.credit_score, 0) * 100_000
    if amount > credit_limit:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            detail=f"مبلغ درخواست بیشتر از سقف مجاز ({credit_limit:,} تومان) است.",
        )
    return locked_applicant


def create_loan(db: Session, applicant: User, payload: LoanCreate) -> LoanDetail:
    locked_applicant = _validate_credit_limit(db, applicant, payload.amount)
    now = utc_now()
    loan_request = LoanRequest(
        applicant=locked_applicant,
        amount=payload.amount,
        purpose=payload.purpose,
        months_count=payload.months_count,
        status=LoanStatus.SUBMITTED,
        created_at=now,
        updated_at=now,
        guarantors=[
            Guarantor(
                name=guarantor.name,
                national_code=guarantor.national_code,
                is_approved=False,
            )
            for guarantor in payload.guarantors
        ],
        history=[
            StatusHistory(
                old_status=None,
                new_status=LoanStatus.SUBMITTED,
                note="ثبت اولیه درخواست توسط متقاضی",
                changed_by=locked_applicant.id,
                created_at=now,
            )
        ],
    )
    db.add(loan_request)
    db.commit()
    return serialize_loan(loan_request)


def list_applicant_loans(db: Session, applicant: User) -> list[LoanDetail]:
    statement = (
        select(LoanRequest)
        .where(LoanRequest.applicant_id == applicant.id)
        .options(*_detail_options())
        .order_by(LoanRequest.created_at.desc(), LoanRequest.id.desc())
    )
    return [serialize_loan(loan_request) for loan_request in db.scalars(statement).all()]


def get_loan_detail(db: Session, loan_id: int, current_user: User) -> LoanDetail:
    if current_user.role is UserRole.REPORTER:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="گزارش‌گر فقط به گزارش آماری دسترسی دارد.",
        )
    return serialize_loan(_get_accessible_loan(db, loan_id, current_user))


def resubmit_loan(db: Session, loan_id: int, applicant: User, payload: LoanCreate) -> LoanDetail:
    loan_request = _get_accessible_loan(db, loan_id, applicant, for_update=True)
    if loan_request.status is not LoanStatus.NEEDS_FIX:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="اصلاح درخواست فقط زمانی مجاز است که وضعیت آن «نیازمند اصلاح» باشد.",
        )
    locked_applicant = _validate_credit_limit(db, applicant, payload.amount)
    loan_request.amount = payload.amount
    loan_request.purpose = payload.purpose
    loan_request.months_count = payload.months_count
    loan_request.guarantors.clear()
    # Flush orphan deletes before adding replacements so the database's
    # per-case guarantor uniqueness constraint also works on resubmission.
    db.flush()
    loan_request.guarantors = [
        Guarantor(
            name=guarantor.name,
            national_code=guarantor.national_code,
            is_approved=False,
        )
        for guarantor in payload.guarantors
    ]
    record_transition(
        loan_request,
        LoanStatus.SUBMITTED,
        locked_applicant,
        "اصلاح و ارسال مجدد درخواست توسط متقاضی",
    )
    db.commit()
    return serialize_loan(loan_request)


def list_staff_loans(
    db: Session,
    *,
    status_filter: LoanStatus | None,
    loan_id: int | None,
    page: int,
    page_size: int,
) -> LoanListResponse:
    conditions = []
    if status_filter is not None:
        conditions.append(LoanRequest.status == status_filter)
    if loan_id is not None:
        conditions.append(LoanRequest.id == loan_id)

    total_statement = select(func.count(LoanRequest.id)).select_from(LoanRequest)
    if conditions:
        total_statement = total_statement.where(*conditions)
    total = int(db.scalar(total_statement) or 0)

    statement = (
        select(LoanRequest)
        .options(*_detail_options())
        .order_by(LoanRequest.created_at.desc(), LoanRequest.id.desc())
        .offset((page - 1) * page_size)
        .limit(page_size)
    )
    if conditions:
        statement = statement.where(*conditions)
    items = [serialize_loan(loan_request) for loan_request in db.scalars(statement).all()]
    return LoanListResponse(items=items, total=total, page=page, page_size=page_size)


def change_loan_status(
    db: Session,
    loan_id: int,
    current_user: User,
    payload: StatusChangeRequest,
) -> LoanDetail:
    loan_request = _get_accessible_loan(db, loan_id, current_user, for_update=True)
    resulting_status = resolve_transition(
        current_user.role,
        loan_request.status,
        payload.new_status,
        loan_request.amount,
        payload.note,
    )
    record_transition(loan_request, resulting_status, current_user, payload.note)
    db.commit()
    return serialize_loan(loan_request)


def add_months_clamped(original_date: date, months: int) -> date:
    month_index = original_date.year * 12 + (original_date.month - 1) + months
    year, zero_based_month = divmod(month_index, 12)
    month = zero_based_month + 1
    day = min(original_date.day, calendar.monthrange(year, month)[1])
    return date(year, month, day)


def pay_loan(db: Session, loan_id: int, manager: User) -> LoanDetail:
    loan_request = _get_accessible_loan(db, loan_id, manager, for_update=True)
    if loan_request.status is not LoanStatus.APPROVED:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="پرداخت فقط برای درخواست‌های وضعیت «تأییدشده» امکان‌پذیر است.",
        )
    if loan_request.installments:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="قسط‌های این درخواست قبلاً ایجاد شده‌اند.",
        )

    payment_time = utc_now()
    base_amount, remainder = divmod(loan_request.amount, loan_request.months_count)
    for index in range(loan_request.months_count):
        installment_amount = base_amount + (1 if index < remainder else 0)
        loan_request.installments.append(
            Installment(
                amount=installment_amount,
                due_date=add_months_clamped(payment_time.date(), index + 1),
                is_paid=False,
                paid_at=None,
            )
        )

    record_transition(
        loan_request,
        LoanStatus.PAID,
        manager,
        "ثبت پرداخت و ایجاد برنامه اقساط توسط مدیر",
    )
    db.commit()
    return serialize_loan(loan_request)


def list_loan_history(db: Session, loan_id: int, current_user: User) -> list[HistoryRead]:
    loan_request = _get_accessible_loan(db, loan_id, current_user)
    return [serialize_history(entry) for entry in loan_request.history]


def get_reporter_summary(db: Session) -> dict[str, int | dict[str, int]]:
    count_rows = db.execute(
        select(LoanRequest.status, func.count(LoanRequest.id)).group_by(LoanRequest.status)
    ).all()
    counts = {loan_status.value: 0 for loan_status in LoanStatus}
    for loan_status, count in count_rows:
        counts[loan_status.value] = int(count)

    paid_case = case((LoanRequest.status == LoanStatus.PAID, LoanRequest.amount), else_=0)
    total_amount, total_loans, paid_amount = db.execute(
        select(
            func.coalesce(func.sum(LoanRequest.amount), 0),
            func.count(LoanRequest.id),
            func.coalesce(func.sum(paid_case), 0),
        ).select_from(LoanRequest)
    ).one()
    return {
        "counts": counts,
        "total_amount": int(total_amount or 0),
        "total_loans": int(total_loans or 0),
        "paid_amount": int(paid_amount or 0),
    }
