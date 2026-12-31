from datetime import date, datetime

from sqlalchemy import BigInteger, Boolean, Date, ForeignKey, Index, Integer, UniqueConstraint, false
from sqlalchemy.orm import Mapped, mapped_column, relationship

from ..core.database import Base


class Installment(Base):
    __tablename__ = "installments"
    __table_args__ = (
        Index("ix_installments_loan_request_id_due_date", "loan_request_id", "due_date"),
        UniqueConstraint("loan_request_id", "due_date", name="uq_installments_loan_request_due_date"),
    )

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    loan_request_id: Mapped[int] = mapped_column(
        ForeignKey(
            "loan_requests.id",
            name="fk_installments_loan_request_id_loan_requests",
            ondelete="RESTRICT",
        ),
        nullable=False,
    )
    amount: Mapped[int] = mapped_column(BigInteger, nullable=False)
    due_date: Mapped[date] = mapped_column(Date, nullable=False)
    is_paid: Mapped[bool] = mapped_column(nullable=False, default=False, server_default=false())
    paid_at: Mapped[datetime | None] = mapped_column(nullable=True)

    loan_request: Mapped["LoanRequest"] = relationship("LoanRequest", back_populates="installments")
