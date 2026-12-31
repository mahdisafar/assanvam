from datetime import datetime
from enum import Enum

from sqlalchemy import Boolean, Enum as SAEnum, Integer, String, UniqueConstraint, func, true
from sqlalchemy.orm import Mapped, mapped_column, relationship

from ..core.database import Base, utc_now


class UserRole(str, Enum):
    APPLICANT = "applicant"
    OFFICER = "officer"
    MANAGER = "manager"
    REPORTER = "reporter"


class User(Base):
    __tablename__ = "users"
    __table_args__ = (UniqueConstraint("email", name="uq_users_email"),)

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    name: Mapped[str] = mapped_column(String(150), nullable=False)
    email: Mapped[str] = mapped_column(String(254), nullable=False)
    password_hash: Mapped[str] = mapped_column(String(255), nullable=False)
    role: Mapped[UserRole] = mapped_column(
        SAEnum(
            UserRole,
            name="user_role",
            native_enum=True,
            values_callable=lambda enum: [member.value for member in enum],
        ),
        nullable=False,
        default=UserRole.APPLICANT,
        server_default="applicant",
    )
    credit_score: Mapped[int] = mapped_column(Integer, nullable=False, default=100, server_default="100")
    is_active: Mapped[bool] = mapped_column(Boolean, nullable=False, default=True, server_default=true())
    created_at: Mapped[datetime] = mapped_column(nullable=False, default=utc_now, server_default=func.now())

    loan_requests: Mapped[list["LoanRequest"]] = relationship(
        "LoanRequest",
        back_populates="applicant",
        cascade="all, delete-orphan",
    )
    status_changes: Mapped[list["StatusHistory"]] = relationship(
        "StatusHistory",
        back_populates="changed_by_user",
        foreign_keys="StatusHistory.changed_by",
    )
