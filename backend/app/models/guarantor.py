from sqlalchemy import Boolean, ForeignKey, Index, Integer, String, UniqueConstraint, false
from sqlalchemy.orm import Mapped, mapped_column, relationship

from ..core.database import Base


class Guarantor(Base):
    __tablename__ = "guarantors"
    __table_args__ = (
        Index("ix_guarantors_loan_request_id", "loan_request_id"),
        UniqueConstraint(
            "loan_request_id",
            "national_code",
            name="uq_guarantors_loan_request_national_code",
        ),
    )

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    loan_request_id: Mapped[int] = mapped_column(
        ForeignKey(
            "loan_requests.id",
            name="fk_guarantors_loan_request_id_loan_requests",
            ondelete="RESTRICT",
        ),
        nullable=False,
    )
    name: Mapped[str] = mapped_column(String(150), nullable=False)
    national_code: Mapped[str] = mapped_column(String(20), nullable=False)
    is_approved: Mapped[bool] = mapped_column(nullable=False, default=False, server_default=false())

    loan_request: Mapped["LoanRequest"] = relationship("LoanRequest", back_populates="guarantors")
