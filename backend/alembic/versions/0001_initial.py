"""initial student loan schema

Revision ID: 0001_initial
Revises:
Create Date: 2026-11-25
"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op

revision: str = "0001_initial"
down_revision: str | None = None
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None

USER_ROLE = sa.Enum(
    "applicant",
    "officer",
    "manager",
    "reporter",
    name="user_role",
)
LOAN_STATUS = sa.Enum(
    "SUBMITTED",
    "UNDER_REVIEW",
    "NEEDS_FIX",
    "OFFICER_APPROVED",
    "APPROVED",
    "REJECTED",
    "PAID",
    "AUTO_ESCALATED",
    name="loan_status",
)


def upgrade() -> None:
    op.create_table(
        "users",
        sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
        sa.Column("name", sa.String(length=150), nullable=False),
        sa.Column("email", sa.String(length=254), nullable=False),
        sa.Column("password_hash", sa.String(length=255), nullable=False),
        sa.Column("role", USER_ROLE, server_default="applicant", nullable=False),
        sa.Column("credit_score", sa.Integer(), server_default=sa.text("100"), nullable=False),
        sa.Column("is_active", sa.Boolean(), server_default=sa.text("1"), nullable=False),
        sa.Column("created_at", sa.DateTime(), server_default=sa.func.now(), nullable=False),
        sa.PrimaryKeyConstraint("id", name="pk_users"),
        sa.UniqueConstraint("email", name="uq_users_email"),
    )

    op.create_table(
        "loan_requests",
        sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
        sa.Column("applicant_id", sa.Integer(), nullable=False),
        sa.Column("amount", sa.BigInteger(), nullable=False),
        sa.Column("purpose", sa.Text(), nullable=False),
        sa.Column("months_count", sa.Integer(), nullable=False),
        sa.Column("status", LOAN_STATUS, server_default="SUBMITTED", nullable=False),
        sa.Column("rejection_reason", sa.Text(), nullable=True),
        sa.Column("created_at", sa.DateTime(), server_default=sa.func.now(), nullable=False),
        sa.Column(
            "updated_at",
            sa.DateTime(),
            server_default=sa.func.now(),
            server_onupdate=sa.func.now(),
            nullable=False,
        ),
        sa.PrimaryKeyConstraint("id", name="pk_loan_requests"),
    )

    op.create_table(
        "guarantors",
        sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
        sa.Column("loan_request_id", sa.Integer(), nullable=False),
        sa.Column("name", sa.String(length=150), nullable=False),
        sa.Column("national_code", sa.String(length=20), nullable=False),
        sa.Column("is_approved", sa.Boolean(), server_default=sa.text("0"), nullable=False),
        sa.PrimaryKeyConstraint("id", name="pk_guarantors"),
    )

    op.create_table(
        "installments",
        sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
        sa.Column("loan_request_id", sa.Integer(), nullable=False),
        sa.Column("amount", sa.BigInteger(), nullable=False),
        sa.Column("due_date", sa.Date(), nullable=False),
        sa.Column("is_paid", sa.Boolean(), server_default=sa.text("0"), nullable=False),
        sa.Column("paid_at", sa.DateTime(), nullable=True),
        sa.PrimaryKeyConstraint("id", name="pk_installments"),
    )

    op.create_table(
        "status_history",
        sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
        sa.Column("loan_request_id", sa.Integer(), nullable=False),
        sa.Column("changed_by", sa.Integer(), nullable=True),
        sa.Column("old_status", LOAN_STATUS, nullable=True),
        sa.Column("new_status", LOAN_STATUS, nullable=False),
        sa.Column("note", sa.Text(), nullable=True),
        sa.Column("created_at", sa.DateTime(), server_default=sa.func.now(), nullable=False),
        sa.PrimaryKeyConstraint("id", name="pk_status_history"),
    )

    op.create_index("ix_loan_requests_status", "loan_requests", ["status"])
    op.create_index("ix_loan_requests_applicant_id", "loan_requests", ["applicant_id"])
    op.create_index("ix_guarantors_loan_request_id", "guarantors", ["loan_request_id"])
    op.create_index(
        "ix_installments_loan_request_id_due_date",
        "installments",
        ["loan_request_id", "due_date"],
    )
    op.create_index("ix_status_history_loan_request_id", "status_history", ["loan_request_id"])
    op.create_index("ix_status_history_changed_by", "status_history", ["changed_by"])

    op.create_foreign_key(
        "fk_loan_requests_applicant_id_users",
        "loan_requests",
        "users",
        ["applicant_id"],
        ["id"],
        ondelete="RESTRICT",
    )
    op.create_foreign_key(
        "fk_guarantors_loan_request_id_loan_requests",
        "guarantors",
        "loan_requests",
        ["loan_request_id"],
        ["id"],
        ondelete="RESTRICT",
    )
    op.create_foreign_key(
        "fk_installments_loan_request_id_loan_requests",
        "installments",
        "loan_requests",
        ["loan_request_id"],
        ["id"],
        ondelete="RESTRICT",
    )
    op.create_foreign_key(
        "fk_status_history_loan_request_id_loan_requests",
        "status_history",
        "loan_requests",
        ["loan_request_id"],
        ["id"],
        ondelete="RESTRICT",
    )
    op.create_foreign_key(
        "fk_status_history_changed_by_users",
        "status_history",
        "users",
        ["changed_by"],
        ["id"],
        ondelete="SET NULL",
    )


def downgrade() -> None:
    op.drop_table("status_history")
    op.drop_table("installments")
    op.drop_table("guarantors")
    op.drop_table("loan_requests")
    op.drop_table("users")
