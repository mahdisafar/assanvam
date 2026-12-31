"""Add loan integrity constraints and indexes for queues.

Revision ID: 0002_integrity_and_queue_indexes
Revises: 0001_initial
Create Date: 2026-12-19
"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op

revision: str = "0002_integrity_and_queue_indexes"
down_revision: str | None = "0001_initial"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def _count(statement: str) -> int:
    return int(op.get_bind().execute(sa.text(statement)).scalar_one())


def upgrade() -> None:
    # Fail before DDL if old data would violate the new constraints. Report only
    # row counts so no personal values are printed into the migration log.
    invalid_amounts = _count("SELECT COUNT(*) FROM loan_requests WHERE amount <= 0")
    invalid_terms = _count("SELECT COUNT(*) FROM loan_requests WHERE months_count < 1 OR months_count > 60")
    invalid_purposes = _count("SELECT COUNT(*) FROM loan_requests WHERE length(trim(purpose)) < 1")
    duplicate_guarantors = _count(
        "SELECT COUNT(*) FROM ("
        "SELECT loan_request_id, national_code FROM guarantors "
        "GROUP BY loan_request_id, national_code HAVING COUNT(*) > 1"
        ") AS duplicate_pairs"
    )
    duplicate_installments = _count(
        "SELECT COUNT(*) FROM ("
        "SELECT loan_request_id, due_date FROM installments "
        "GROUP BY loan_request_id, due_date HAVING COUNT(*) > 1"
        ") AS duplicate_dates"
    )
    violations = {
        "amount <= 0": invalid_amounts,
        "term outside 1..60": invalid_terms,
        "empty purpose": invalid_purposes,
        "duplicate guarantor per case": duplicate_guarantors,
        "duplicate installment due date": duplicate_installments,
    }
    found = {rule: count for rule, count in violations.items() if count}
    if found:
        raise RuntimeError(
            "Migration 0002 stopped before schema changes; resolve these aggregate data issues first: "
            + ", ".join(f"{rule}={count}" for rule, count in found.items())
        )

    with op.batch_alter_table("loan_requests") as batch:
        batch.create_check_constraint("ck_loan_requests_amount_positive", "amount > 0")
        batch.create_check_constraint(
            "ck_loan_requests_months_count_range",
            "months_count BETWEEN 1 AND 60",
        )
        batch.create_check_constraint(
            "ck_loan_requests_purpose_not_empty",
            "length(trim(purpose)) >= 1",
        )

    with op.batch_alter_table("guarantors") as batch:
        batch.create_unique_constraint(
            "uq_guarantors_loan_request_national_code",
            ["loan_request_id", "national_code"],
        )

    with op.batch_alter_table("installments") as batch:
        batch.create_unique_constraint(
            "uq_installments_loan_request_due_date",
            ["loan_request_id", "due_date"],
        )

    op.drop_index("ix_loan_requests_status", table_name="loan_requests")
    op.create_index(
        "ix_loan_requests_status_created_at_id",
        "loan_requests",
        ["status", "created_at", "id"],
    )
    op.create_index(
        "ix_loan_requests_status_updated_at_id",
        "loan_requests",
        ["status", "updated_at", "id"],
    )
    op.create_index("ix_loan_requests_created_at_id", "loan_requests", ["created_at", "id"])


def downgrade() -> None:
    op.drop_index("ix_loan_requests_created_at_id", table_name="loan_requests")
    op.drop_index("ix_loan_requests_status_updated_at_id", table_name="loan_requests")
    op.drop_index("ix_loan_requests_status_created_at_id", table_name="loan_requests")
    op.create_index("ix_loan_requests_status", "loan_requests", ["status"])

    with op.batch_alter_table("installments") as batch:
        batch.drop_constraint("uq_installments_loan_request_due_date", type_="unique")
    with op.batch_alter_table("guarantors") as batch:
        batch.drop_constraint("uq_guarantors_loan_request_national_code", type_="unique")
    with op.batch_alter_table("loan_requests") as batch:
        batch.drop_constraint("ck_loan_requests_purpose_not_empty", type_="check")
        batch.drop_constraint("ck_loan_requests_months_count_range", type_="check")
        batch.drop_constraint("ck_loan_requests_amount_positive", type_="check")
