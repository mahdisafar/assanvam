#!/usr/bin/env python3
# داده‌های این فایل کاملاً ساختگی و فقط برای نمایش و توسعه پروژه صندوق دانشجویی هستند.
# ایمیل‌ها، اسامی، کدهای ملی و درخواست‌ها هیچ ارتباطی با افراد یا وام‌های واقعی ندارند.

from datetime import timedelta
from pathlib import Path
import sys

PROJECT_ROOT = Path(__file__).resolve().parents[1]
if str(PROJECT_ROOT) not in sys.path:
    sys.path.insert(0, str(PROJECT_ROOT))

from sqlalchemy import select
from sqlalchemy.exc import SQLAlchemyError

from backend.app.core.database import SessionLocal, utc_now
from backend.app.core.config import settings
from backend.app.core.security import hash_password
from backend.app.models.guarantor import Guarantor
from backend.app.models.installment import Installment
from backend.app.models.loan import LoanRequest, LoanStatus
from backend.app.models.status_history import StatusHistory
from backend.app.models.user import User, UserRole
from backend.app.services.loan_service import add_months_clamped

if hasattr(sys.stdout, "reconfigure"):
    sys.stdout.reconfigure(encoding="utf-8")

SYNTHETIC_PURPOSE_PREFIX = "[داده ساختگی]"


def ensure_user(db, *, name: str, email: str, role: UserRole, credit_score: int) -> User:
    user = db.scalar(select(User).where(User.email == email))
    if user is None:
        if settings.SEED_PASSWORD is None:
            raise RuntimeError(
                "Set a strong SEED_PASSWORD in the local .env before creating demo accounts."
            )
        user = User(
            name=name,
            email=email,
            password_hash=hash_password(settings.SEED_PASSWORD.get_secret_value()),
            role=role,
            credit_score=credit_score,
            is_active=True,
        )
        db.add(user)
    # Existing seed accounts are deliberately left as-is. Re-running startup
    # must not reset a changed password, role, score, or account activation.
    db.flush()
    return user


def history_entry(
    old_status: LoanStatus | None,
    new_status: LoanStatus,
    actor: User,
    note: str,
    created_at,
) -> StatusHistory:
    return StatusHistory(
        old_status=old_status,
        new_status=new_status,
        changed_by=actor.id,
        note=note,
        created_at=created_at,
    )


def find_synthetic_loan(db, applicant: User, purpose: str) -> LoanRequest | None:
    return db.scalar(
        select(LoanRequest).where(
            LoanRequest.applicant_id == applicant.id,
            LoanRequest.purpose == purpose,
        )
    )


def main() -> None:
    now = utc_now()
    try:
        with SessionLocal() as db, db.begin():
            applicant = ensure_user(
                db,
                name="متقاضی نمونه",
                email="applicant@example.com",
                role=UserRole.APPLICANT,
                credit_score=120,
            )
            ensure_user(
                db,
                name="متقاضی نمونه دوم",
                email="applicant2@example.com",
                role=UserRole.APPLICANT,
                credit_score=100,
            )
            officer = ensure_user(
                db,
                name="کارشناس نمونه",
                email="officer@example.com",
                role=UserRole.OFFICER,
                credit_score=100,
            )
            manager = ensure_user(
                db,
                name="مدیر نمونه",
                email="manager@example.com",
                role=UserRole.MANAGER,
                credit_score=100,
            )
            reporter = ensure_user(
                db,
                name="گزارشگر نمونه",
                email="reporter@example.com",
                role=UserRole.REPORTER,
                credit_score=100,
            )

            submitted_purpose = f"{SYNTHETIC_PURPOSE_PREFIX} خرید تجهیزات آموزشی"
            if find_synthetic_loan(db, applicant, submitted_purpose) is None:
                created_at = now - timedelta(hours=12)
                db.add(
                    LoanRequest(
                        applicant=applicant,
                        amount=8_000_000,
                        purpose=submitted_purpose,
                        months_count=6,
                        status=LoanStatus.SUBMITTED,
                        created_at=created_at,
                        updated_at=created_at,
                        guarantors=[
                            Guarantor(name="ضامن ساختگی یک", national_code="0000000001", is_approved=False),
                            Guarantor(name="ضامن ساختگی دو", national_code="0000000002", is_approved=False),
                        ],
                        history=[
                            history_entry(
                                None,
                                LoanStatus.SUBMITTED,
                                applicant,
                                "ثبت درخواست ساختگی توسط متقاضی",
                                created_at,
                            )
                        ],
                    )
                )

            officer_approved_purpose = f"{SYNTHETIC_PURPOSE_PREFIX} توسعه کسب‌وکار دانشجویی"
            if find_synthetic_loan(db, applicant, officer_approved_purpose) is None:
                created_at = now - timedelta(days=5)
                reviewed_at = created_at + timedelta(hours=2)
                approved_at = created_at + timedelta(hours=5)
                db.add(
                    LoanRequest(
                        applicant=applicant,
                        amount=12_000_000,
                        purpose=officer_approved_purpose,
                        months_count=12,
                        status=LoanStatus.OFFICER_APPROVED,
                        created_at=created_at,
                        updated_at=approved_at,
                        guarantors=[
                            Guarantor(name="ضامن ساختگی سه", national_code="0000000003", is_approved=True),
                            Guarantor(name="ضامن ساختگی چهار", national_code="0000000004", is_approved=True),
                        ],
                        history=[
                            history_entry(
                                None,
                                LoanStatus.SUBMITTED,
                                applicant,
                                "ثبت درخواست ساختگی توسط متقاضی",
                                created_at,
                            ),
                            history_entry(
                                LoanStatus.SUBMITTED,
                                LoanStatus.UNDER_REVIEW,
                                officer,
                                "شروع بررسی درخواست توسط کارشناس",
                                reviewed_at,
                            ),
                            history_entry(
                                LoanStatus.UNDER_REVIEW,
                                LoanStatus.OFFICER_APPROVED,
                                officer,
                                "تأیید کارشناسی درخواست بیش از ده میلیون تومان",
                                approved_at,
                            ),
                        ],
                    )
                )

            paid_purpose = f"{SYNTHETIC_PURPOSE_PREFIX} هزینه آموزش و کتاب"
            if find_synthetic_loan(db, applicant, paid_purpose) is None:
                created_at = now - timedelta(days=20)
                reviewed_at = created_at + timedelta(days=1)
                approved_at = created_at + timedelta(days=2)
                payment_date = (now - timedelta(days=2)).date()
                paid_at = now - timedelta(days=2)
                db.add(
                    LoanRequest(
                        applicant=applicant,
                        amount=9_000_000,
                        purpose=paid_purpose,
                        months_count=3,
                        status=LoanStatus.PAID,
                        created_at=created_at,
                        updated_at=paid_at,
                        guarantors=[
                            Guarantor(name="ضامن ساختگی پنج", national_code="0000000005", is_approved=True),
                            Guarantor(name="ضامن ساختگی شش", national_code="0000000006", is_approved=True),
                        ],
                        installments=[
                            Installment(
                                amount=3_000_000,
                                due_date=add_months_clamped(payment_date, month_number),
                                is_paid=False,
                                paid_at=None,
                            )
                            for month_number in range(1, 4)
                        ],
                        history=[
                            history_entry(
                                None,
                                LoanStatus.SUBMITTED,
                                applicant,
                                "ثبت درخواست ساختگی توسط متقاضی",
                                created_at,
                            ),
                            history_entry(
                                LoanStatus.SUBMITTED,
                                LoanStatus.UNDER_REVIEW,
                                officer,
                                "شروع بررسی درخواست توسط کارشناس",
                                reviewed_at,
                            ),
                            history_entry(
                                LoanStatus.UNDER_REVIEW,
                                LoanStatus.APPROVED,
                                officer,
                                "تأیید خودکار درخواست کمتر از ده میلیون تومان",
                                approved_at,
                            ),
                            history_entry(
                                LoanStatus.APPROVED,
                                LoanStatus.PAID,
                                manager,
                                "ثبت پرداخت و ایجاد سه قسط ساختگی",
                                paid_at,
                            ),
                        ],
                    )
                )
    except SQLAlchemyError:
        raise SystemExit("ایجاد داده‌های ساختگی ناموفق بود؛ اتصال و جدول‌های پایگاه داده را بررسی کنید.") from None

    print("داده‌های ساختگی با موفقیت بررسی شدند: ۵ حساب نمونه و حداکثر ۳ درخواست نمونه.")


if __name__ == "__main__":
    main()
