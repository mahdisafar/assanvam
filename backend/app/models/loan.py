from datetime import datetime
from enum import Enum

from sqlalchemy import BigInteger, CheckConstraint, Enum as SAEnum, ForeignKey, Index, Integer, Text, func
from sqlalchemy.orm import Mapped, mapped_column, relationship

from ..core.database import Base, utc_now


class LoanStatus(str, Enum):
    SUBMITTED = "SUBMITTED"
    UNDER_REVIEW = "UNDER_REVIEW"
    NEEDS_FIX = "NEEDS_FIX"
    OFFICER_APPROVED = "OFFICER_APPROVED"
    APPROVED = "APPROVED"
    REJECTED = "REJECTED"
    PAID = "PAID"
    AUTO_ESCALATED = "AUTO_ESCALATED"


class LoanRequest(Base):
    __tablename__ = "loan_requests"
    __table_args__ = (
        CheckConstraint("amount > 0", name="ck_loan_requests_amount_positive"),
        CheckConstraint("months_count BETWEEN 1 AND 60", name="ck_loan_requests_months_count_range"),
        CheckConstraint("length(trim(purpose)) >= 1", name="ck_loan_requests_purpose_not_empty"),
        Index("ix_loan_requests_status_created_at_id", "status", "created_at", "id"),
        Index("ix_loan_requests_status_updated_at_id", "status", "updated_at", "id"),
        Index("ix_loan_requests_created_at_id", "created_at", "id"),
        Index("ix_loan_requests_applicant_id", "applicant_id"),
    )

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    applicant_id: Mapped[int] = mapped_column(
        ForeignKey("users.id", name="fk_loan_requests_applicant_id_users", ondelete="RESTRICT"),
        nullable=False,
    )
    amount: Mapped[int] = mapped_column(BigInteger, nullable=False)
    purpose: Mapped[str] = mapped_column(Text, nullable=False)
    months_count: Mapped[int] = mapped_column(Integer, nullable=False)
    status: Mapped[LoanStatus] = mapped_column(
        SAEnum(
            LoanStatus,
            name="loan_status",
            native_enum=True,
            values_callable=lambda enum: [member.value for member in enum],
        ),
        nullable=False,
        server_default="SUBMITTED",
    )
    rejection_reason: Mapped[str | None] = mapped_column(Text, nullable=True)
    created_at: Mapped[datetime] = mapped_column(
        nullable=False,
        default=utc_now,
        server_default=func.now(),
    )
    updated_at: Mapped[datetime] = mapped_column(
        nullable=False,
        default=utc_now,
        onupdate=utc_now,
        server_default=func.now(),
        server_onupdate=func.now(),
    )

    applicant: Mapped["User"] = relationship("User", back_populates="loan_requests")
    guarantors: Mapped[list["Guarantor"]] = relationship(
        "Guarantor",
        back_populates="loan_request",
        cascade="all, delete-orphan",
        order_by="Guarantor.id",
    )
    installments: Mapped[list["Installment"]] = relationship(
        "Installment",
        back_populates="loan_request",
        cascade="all, delete-orphan",
        order_by="Installment.due_date",
    )
    history: Mapped[list["StatusHistory"]] = relationship(
        "StatusHistory",
        back_populates="loan_request",
        cascade="all, delete-orphan",
        order_by="StatusHistory.created_at, StatusHistory.id",
    )
