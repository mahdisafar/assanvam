from datetime import datetime

from sqlalchemy import Enum as SAEnum, ForeignKey, Index, Integer, Text, func
from sqlalchemy.orm import Mapped, mapped_column, relationship

from ..core.database import Base, utc_now
from .loan import LoanStatus


class StatusHistory(Base):
    __tablename__ = "status_history"
    __table_args__ = (
        Index("ix_status_history_loan_request_id", "loan_request_id"),
        Index("ix_status_history_changed_by", "changed_by"),
    )

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    loan_request_id: Mapped[int] = mapped_column(
        ForeignKey(
            "loan_requests.id",
            name="fk_status_history_loan_request_id_loan_requests",
            ondelete="RESTRICT",
        ),
        nullable=False,
    )
    changed_by: Mapped[int | None] = mapped_column(
        ForeignKey("users.id", name="fk_status_history_changed_by_users", ondelete="SET NULL"),
        nullable=True,
    )
    old_status: Mapped[LoanStatus | None] = mapped_column(
        SAEnum(
            LoanStatus,
            name="loan_status",
            native_enum=True,
            values_callable=lambda enum: [member.value for member in enum],
        ),
        nullable=True,
    )
    new_status: Mapped[LoanStatus] = mapped_column(
        SAEnum(
            LoanStatus,
            name="loan_status",
            native_enum=True,
            values_callable=lambda enum: [member.value for member in enum],
        ),
        nullable=False,
    )
    note: Mapped[str | None] = mapped_column(Text, nullable=True)
    created_at: Mapped[datetime] = mapped_column(
        nullable=False,
        default=utc_now,
        server_default=func.now(),
    )

    loan_request: Mapped["LoanRequest"] = relationship("LoanRequest", back_populates="history")
    changed_by_user: Mapped["User | None"] = relationship(
        "User",
        back_populates="status_changes",
        foreign_keys=[changed_by],
    )
