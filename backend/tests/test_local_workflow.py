from __future__ import annotations

import sys
import importlib.util
import logging
import sqlite3
import time
from datetime import datetime, timedelta
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from threading import Thread
from urllib.error import HTTPError
from urllib.request import urlopen

import pytest
from alembic.migration import MigrationContext
from alembic.operations import Operations
from fastapi.testclient import TestClient
from sqlalchemy import create_engine, func, select, text
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import sessionmaker
from sqlalchemy.pool import StaticPool

PROJECT_ROOT = Path(__file__).resolve().parents[2]
if str(PROJECT_ROOT) not in sys.path:
    sys.path.insert(0, str(PROJECT_ROOT))
if str(PROJECT_ROOT / "backend") not in sys.path:
    sys.path.insert(0, str(PROJECT_ROOT / "backend"))

from app.core.database import Base, get_db  # noqa: E402
from app.core.security import hash_password  # noqa: E402
from app.main import app  # noqa: E402
from app.models.guarantor import Guarantor  # noqa: E402
from app.models.installment import Installment  # noqa: E402
from app.models.loan import LoanRequest, LoanStatus  # noqa: E402
from app.models.status_history import StatusHistory  # noqa: E402
from app.models.user import User, UserRole  # noqa: E402
from app.services.loan_service import add_months_clamped  # noqa: E402
import app.services.loan_service as loan_service  # noqa: E402
from app.services.scheduler import escalate_overdue_loans  # noqa: E402


engine = create_engine(
    "sqlite://",
    connect_args={"check_same_thread": False},
    poolclass=StaticPool,
)
TestSession = sessionmaker(bind=engine, autoflush=False, expire_on_commit=False)


def add_user(db, name: str, email: str, role: UserRole, score: int = 100) -> User:
    user = User(name=name, email=email, password_hash=hash_password("test-password-123"), role=role, credit_score=score, is_active=True)
    db.add(user)
    db.flush()
    return user


def credentials(client: TestClient, email: str) -> dict[str, str]:
    response = client.post("/api/auth/login", json={"email": email, "password": "test-password-123"})
    assert response.status_code == 200, response.text
    return {"Authorization": "Bearer " + response.json()["access_token"]}


def payload(amount: int = 12_000_000) -> dict:
    return {"amount": amount, "purpose": "شهریه ساختگی", "months_count": 12, "guarantors": [
        {"name": "ضامن یک ساختگی", "national_code": "0000000001"},
        {"name": "ضامن دو ساختگی", "national_code": "0000000002"},
    ]}


def setup_function() -> None:
    Base.metadata.drop_all(engine)
    Base.metadata.create_all(engine)
    with TestSession.begin() as db:
        add_user(db, "متقاضی یک", "a@example.com", UserRole.APPLICANT, 120)
        add_user(db, "متقاضی دو", "b@example.com", UserRole.APPLICANT, 100)
        add_user(db, "کارشناس", "officer@example.com", UserRole.OFFICER)
        add_user(db, "مدیر", "manager@example.com", UserRole.MANAGER)
        add_user(db, "گزارشگر", "reporter@example.com", UserRole.REPORTER)


def override_db():
    with TestSession() as db:
        yield db


def test_full_loan_flow_and_persistent_history() -> None:
    app.dependency_overrides[get_db] = override_db
    try:
        with TestClient(app) as client:
            applicant = credentials(client, "a@example.com")
            officer = credentials(client, "officer@example.com")
            manager = credentials(client, "manager@example.com")
            created = client.post("/api/loans", json=payload(), headers=applicant)
            assert created.status_code == 201, created.text
            loan_id = created.json()["id"]
            assert len(created.json()["guarantors"]) == 2
            assert [x["new_status"] for x in created.json()["history"]] == ["SUBMITTED"]
            assert client.patch(f"/api/loans/{loan_id}/status", json={"new_status": "UNDER_REVIEW"}, headers=officer).status_code == 200
            assert client.patch(f"/api/loans/{loan_id}/status", json={"new_status": "OFFICER_APPROVED"}, headers=officer).json()["status"] == "OFFICER_APPROVED"
            assert client.patch(f"/api/loans/{loan_id}/status", json={"new_status": "APPROVED"}, headers=manager).json()["status"] == "APPROVED"
            paid = client.post(f"/api/loans/{loan_id}/pay", headers=manager)
            assert paid.status_code == 200, paid.text
            installments = paid.json()["installments"]
            assert len(installments) == 12
            assert sum(item["amount"] for item in installments) == 12_000_000
            assert paid.json()["status"] == "PAID"
            assert client.post(f"/api/loans/{loan_id}/pay", headers=manager).status_code == 409
            reread = client.get(f"/api/loans/{loan_id}", headers=applicant)
            assert reread.status_code == 200 and reread.json()["status"] == "PAID"
            assert len(reread.json()["history"]) == 5
        # A separate client models a second browser session after the first exits.
        with TestClient(app) as second_browser:
            signed_in_again = credentials(second_browser, "a@example.com")
            after_relogin = second_browser.get(f"/api/loans/{loan_id}", headers=signed_in_again)
            assert after_relogin.status_code == 200
            assert after_relogin.json()["status"] == "PAID"
    finally:
        app.dependency_overrides.clear()


def test_validation_role_and_owner_access() -> None:
    app.dependency_overrides[get_db] = override_db
    try:
        with TestClient(app) as client:
            a, b = credentials(client, "a@example.com"), credentials(client, "b@example.com")
            officer, reporter = credentials(client, "officer@example.com"), credentials(client, "reporter@example.com")
            assert client.post("/api/loans", json=payload(12_000_001), headers=a).status_code == 422
            empty_purpose = payload(8_000_000)
            empty_purpose["purpose"] = "   "
            assert client.post("/api/loans", json=empty_purpose, headers=a).status_code == 422
            long_term = payload(8_000_000)
            long_term["months_count"] = 61
            assert client.post("/api/loans", json=long_term, headers=a).status_code == 422
            blank_guarantor = payload(8_000_000)
            blank_guarantor["guarantors"][0]["name"] = "  "
            assert client.post("/api/loans", json=blank_guarantor, headers=a).status_code == 422
            dup = payload()
            dup["guarantors"][1]["national_code"] = dup["guarantors"][0]["national_code"]
            assert client.post("/api/loans", json=dup, headers=a).status_code == 422
            assert client.post("/api/loans", json=payload(8_000_000), headers=b).status_code == 201
            loan_id = client.post("/api/loans", json=payload(8_000_000), headers=a).json()["id"]
            assert client.get(f"/api/loans/{loan_id}", headers=b).status_code == 403
            assert client.get(f"/api/loans/{loan_id}/history", headers=b).status_code == 403
            assert client.patch(f"/api/loans/{loan_id}", json=payload(), headers=b).status_code == 403
            assert client.get(f"/api/loans/{loan_id}", headers=reporter).status_code == 403
            assert client.get(f"/api/loans/{loan_id}/history", headers=reporter).status_code == 403
            assert client.get(f"/api/loans/{loan_id}").status_code == 401
            assert client.post(f"/api/loans/{loan_id}/pay").status_code == 401
            assert client.post(f"/api/loans/{loan_id}/pay", headers=a).status_code == 403
            assert client.patch(f"/api/loans/{loan_id}/status", json={"new_status": "APPROVED"}, headers=officer).status_code == 409
            with TestSession() as db:
                assert db.scalar(select(func.count(LoanRequest.id))) == 2
                assert db.scalar(select(func.count(StatusHistory.id))) == 2
                assert db.scalar(select(func.count(Installment.id))) == 0
                assert db.scalar(select(LoanRequest.status).where(LoanRequest.id == loan_id)) == LoanStatus.SUBMITTED
    finally:
        app.dependency_overrides.clear()


def test_hostile_purpose_is_plain_data_and_keeps_database_available() -> None:
    app.dependency_overrides[get_db] = override_db
    hostile_purpose = '<img src=x onerror="alert(1)">\'; DROP TABLE users; --'
    try:
        with TestClient(app) as client:
            applicant = credentials(client, "a@example.com")
            hostile_payload = payload(8_000_000)
            hostile_payload["purpose"] = hostile_purpose
            created = client.post("/api/loans", json=hostile_payload, headers=applicant)
            assert created.status_code == 201, created.text
            loan_id = created.json()["id"]
            reread = client.get(f"/api/loans/{loan_id}", headers=applicant)
            assert reread.status_code == 200
            assert reread.json()["purpose"] == hostile_purpose
            assert client.get("/api/auth/me", headers=applicant).status_code == 200
        with TestSession() as db:
            assert db.scalar(select(func.count(User.id))) == 5
            assert db.scalar(select(func.count(LoanRequest.id))) == 1
    finally:
        app.dependency_overrides.clear()


def test_note_required_staff_filter_and_resubmission() -> None:
    app.dependency_overrides[get_db] = override_db
    try:
        with TestClient(app) as client:
            applicant, officer = credentials(client, "a@example.com"), credentials(client, "officer@example.com")
            first = client.post("/api/loans", json=payload(), headers=applicant).json()
            second = client.post("/api/loans", json=payload(10_000_000), headers=applicant).json()
            response = client.get("/api/officer/loans", params={"loan_id": first["id"], "page": 1}, headers=officer)
            assert response.status_code == 200 and response.json()["total"] == 1
            assert [entry["id"] for entry in response.json()["items"]] == [first["id"]]
            assert second["id"] != first["id"]
            assert client.patch(f"/api/loans/{first['id']}", json=payload(), headers=applicant).status_code == 409
            client.patch(f"/api/loans/{first['id']}/status", json={"new_status": "UNDER_REVIEW"}, headers=officer)
            assert client.patch(f"/api/loans/{first['id']}/status", json={"new_status": "NEEDS_FIX", "note": "  "}, headers=officer).status_code == 422
            fixed = client.patch(f"/api/loans/{first['id']}/status", json={"new_status": "NEEDS_FIX", "note": "نام ضامن را اصلاح کنید"}, headers=officer)
            assert fixed.status_code == 200
            changed = payload()
            changed["purpose"] = "هدف اصلاح‌شده"
            resent = client.patch(f"/api/loans/{first['id']}", json=changed, headers=applicant)
            assert resent.status_code == 200 and resent.json()["id"] == first["id"]
            assert resent.json()["status"] == "SUBMITTED"
    finally:
        app.dependency_overrides.clear()


def test_escalated_case_can_resume_and_month_end_is_clamped() -> None:
    app.dependency_overrides[get_db] = override_db
    try:
        with TestSession.begin() as db:
            applicant = db.scalar(select(User).where(User.email == "a@example.com"))
            db.add(LoanRequest(applicant=applicant, amount=1_000_000, purpose="ارجاع ساختگی", months_count=1,
                status=LoanStatus.AUTO_ESCALATED, created_at=datetime(2026, 1, 1), updated_at=datetime(2026, 1, 1),
                history=[StatusHistory(old_status=LoanStatus.SUBMITTED, new_status=LoanStatus.AUTO_ESCALATED,
                    note="ارجاع آزمون", changed_by=None, created_at=datetime(2026, 1, 5))]))
        with TestClient(app) as client:
            officer = credentials(client, "officer@example.com")
            with TestSession() as db:
                loan_id = db.scalar(select(LoanRequest.id).where(LoanRequest.status == LoanStatus.AUTO_ESCALATED))
            resumed = client.patch(f"/api/loans/{loan_id}/status", json={"new_status": "UNDER_REVIEW"}, headers=officer)
            assert resumed.status_code == 200 and resumed.json()["status"] == "UNDER_REVIEW"
        assert add_months_clamped(datetime(2026, 1, 31).date(), 1).isoformat() == "2026-02-28"
    finally:
        app.dependency_overrides.clear()


def test_registration_login_and_role_assignment() -> None:
    app.dependency_overrides[get_db] = override_db
    try:
        with TestClient(app) as client:
            registration = {
                "name": "متقاضی آزمایشی",
                "email": "new-applicant@example.com",
                "password": "synthetic-password-123",
            }
            created = client.post("/api/auth/register", json=registration)
            assert created.status_code == 201
            assert created.json()["role"] == "applicant"
            assert created.json()["credit_score"] == 100
            assert client.post("/api/auth/register", json=registration).status_code == 409
            forged_role = {**registration, "email": "forged@example.com", "role": "manager"}
            assert client.post("/api/auth/register", json=forged_role).status_code == 422
            assert client.post("/api/auth/login", json={"email": registration["email"], "password": "wrong"}).status_code == 401
            signed_in = client.post("/api/auth/login", json={"email": registration["email"], "password": registration["password"]})
            assert signed_in.status_code == 200
            headers = {"Authorization": f"Bearer {signed_in.json()['access_token']}"}
            assert client.get("/api/auth/me", headers=headers).json()["role"] == "applicant"
            assert client.get("/api/auth/me").status_code == 401
    finally:
        app.dependency_overrides.clear()


def test_same_high_score_applicant_hits_exact_manager_threshold() -> None:
    app.dependency_overrides[get_db] = override_db
    try:
        with TestClient(app) as client:
            applicant = credentials(client, "a@example.com")
            officer = credentials(client, "officer@example.com")
            manager = credentials(client, "manager@example.com")
            at_limit = client.post("/api/loans", json=payload(10_000_000), headers=applicant).json()
            above_limit = client.post("/api/loans", json=payload(10_000_001), headers=applicant).json()
            for case in (at_limit, above_limit):
                assert client.patch(f"/api/loans/{case['id']}/status", json={"new_status": "UNDER_REVIEW"}, headers=officer).status_code == 200
            direct = client.patch(
                f"/api/loans/{at_limit['id']}/status",
                json={"new_status": "OFFICER_APPROVED"},
                headers=officer,
            )
            escalated = client.patch(
                f"/api/loans/{above_limit['id']}/status",
                json={"new_status": "OFFICER_APPROVED"},
                headers=officer,
            )
            assert direct.json()["status"] == "APPROVED"
            assert escalated.json()["status"] == "OFFICER_APPROVED"
            assert client.patch(
                f"/api/loans/{above_limit['id']}/status",
                json={"new_status": "APPROVED"},
                headers=officer,
            ).status_code == 409
            assert client.patch(
                f"/api/loans/{above_limit['id']}/status",
                json={"new_status": "APPROVED"},
                headers=manager,
            ).json()["status"] == "APPROVED"
    finally:
        app.dependency_overrides.clear()


def test_payment_is_atomic_and_survives_a_second_login(monkeypatch) -> None:
    app.dependency_overrides[get_db] = override_db
    try:
        with TestClient(app, raise_server_exceptions=False) as client:
            applicant = credentials(client, "a@example.com")
            officer = credentials(client, "officer@example.com")
            manager = credentials(client, "manager@example.com")
            case = client.post("/api/loans", json=payload(11_999_999), headers=applicant).json()
            loan_id = case["id"]
            client.patch(f"/api/loans/{loan_id}/status", json={"new_status": "UNDER_REVIEW"}, headers=officer)
            client.patch(f"/api/loans/{loan_id}/status", json={"new_status": "OFFICER_APPROVED"}, headers=officer)
            client.patch(f"/api/loans/{loan_id}/status", json={"new_status": "APPROVED"}, headers=manager)
            with TestSession() as db:
                history_before = db.scalar(select(func.count(StatusHistory.id)).where(StatusHistory.loan_request_id == loan_id))

            original_record_transition = loan_service.record_transition

            def fail_before_commit(*_args, **_kwargs):
                raise RuntimeError("synthetic test failure")

            monkeypatch.setattr(loan_service, "record_transition", fail_before_commit)
            failed = client.post(f"/api/loans/{loan_id}/pay", headers=manager)
            assert failed.status_code == 500
            assert "synthetic test failure" not in failed.text
            with TestSession() as db:
                persisted = db.get(LoanRequest, loan_id)
                assert persisted.status is LoanStatus.APPROVED
                assert len(persisted.installments) == 0
                assert db.scalar(select(func.count(StatusHistory.id)).where(StatusHistory.loan_request_id == loan_id)) == history_before

            monkeypatch.setattr(loan_service, "record_transition", original_record_transition)
            fixed_payment_time = datetime(2026, 1, 31, 12, 0, 0)
            monkeypatch.setattr(loan_service, "utc_now", lambda: fixed_payment_time)
            paid = client.post(f"/api/loans/{loan_id}/pay", headers=manager)
            assert paid.status_code == 200, paid.text
            installments = paid.json()["installments"]
            assert len(installments) == 12
            assert all(item["amount"] == 1_000_000 for item in installments[:11])
            assert installments[-1]["amount"] == 999_999
            assert sum(item["amount"] for item in installments) == 11_999_999
            assert installments[0]["due_date"] == "2026-02-28"
            assert client.post(f"/api/loans/{loan_id}/pay", headers=manager).status_code == 409

        with TestClient(app) as second_browser:
            signed_in = credentials(second_browser, "a@example.com")
            reopened = second_browser.get(f"/api/loans/{loan_id}", headers=signed_in)
            assert reopened.status_code == 200
            assert reopened.json()["status"] == "PAID"
            assert len(reopened.json()["installments"]) == 12
    finally:
        app.dependency_overrides.clear()


def test_auto_escalation_uses_resubmission_time_and_runs_once() -> None:
    app.dependency_overrides[get_db] = override_db
    fixed_now = datetime(2026, 2, 10, 12, 0, 0)
    try:
        with TestSession.begin() as db:
            applicant = db.scalar(select(User).where(User.email == "a@example.com"))
            cases = [
                LoanRequest(applicant=applicant, amount=1_000_000, purpose="درخواست قدیمی", months_count=1,
                    status=LoanStatus.SUBMITTED, created_at=fixed_now - timedelta(days=8), updated_at=fixed_now - timedelta(days=4)),
                LoanRequest(applicant=applicant, amount=1_000_000, purpose="درخواست تازه", months_count=1,
                    status=LoanStatus.SUBMITTED, created_at=fixed_now - timedelta(days=1), updated_at=fixed_now - timedelta(hours=2)),
                LoanRequest(applicant=applicant, amount=1_000_000, purpose="ارسال مجدد تازه", months_count=1,
                    status=LoanStatus.SUBMITTED, created_at=fixed_now - timedelta(days=9), updated_at=fixed_now - timedelta(hours=1)),
                LoanRequest(applicant=applicant, amount=1_000_000, purpose="در حال بررسی قدیمی", months_count=1,
                    status=LoanStatus.UNDER_REVIEW, created_at=fixed_now - timedelta(days=8), updated_at=fixed_now - timedelta(days=4)),
            ]
            for case in cases:
                case.history.append(StatusHistory(old_status=None, new_status=case.status, note="ساخت داده آزمون", changed_by=applicant.id, created_at=case.created_at))
                db.add(case)

        with TestSession() as db:
            assert escalate_overdue_loans(db, now=fixed_now) == 1
        with TestSession() as db:
            assert escalate_overdue_loans(db, now=fixed_now) == 0
            saved = db.scalars(select(LoanRequest).where(LoanRequest.purpose.in_([
                "درخواست قدیمی", "درخواست تازه", "ارسال مجدد تازه", "در حال بررسی قدیمی",
            ])).order_by(LoanRequest.id)).all()
            by_purpose = {case.purpose: case for case in saved}
            stale = by_purpose["درخواست قدیمی"]
            assert stale.status is LoanStatus.AUTO_ESCALATED
            assert stale.updated_at == fixed_now
            assert len(stale.history) == 2
            assert stale.history[-1].changed_by is None
            assert by_purpose["درخواست تازه"].status is LoanStatus.SUBMITTED
            assert by_purpose["ارسال مجدد تازه"].status is LoanStatus.SUBMITTED
            assert by_purpose["در حال بررسی قدیمی"].status is LoanStatus.UNDER_REVIEW
            escalated_id = stale.id

        with TestClient(app) as client:
            officer = credentials(client, "officer@example.com")
            resumed = client.patch(f"/api/loans/{escalated_id}/status", json={"new_status": "UNDER_REVIEW"}, headers=officer)
            assert resumed.status_code == 200
            assert resumed.json()["status"] == "UNDER_REVIEW"
    finally:
        app.dependency_overrides.clear()


def test_staff_filters_and_local_list_p95() -> None:
    app.dependency_overrides[get_db] = override_db
    try:
        with TestSession.begin() as db:
            applicant = db.scalar(select(User).where(User.email == "a@example.com"))
            for index in range(100):
                created_at = datetime(2026, 1, 1, 0, 0, 0) + timedelta(minutes=index)
                db.add(LoanRequest(
                    applicant=applicant,
                    amount=1_000_000 + index,
                    purpose=f"پروندهٔ ساختگی {index}",
                    months_count=12,
                    status=LoanStatus.SUBMITTED,
                    created_at=created_at,
                    updated_at=created_at,
                ))
        with TestClient(app) as client:
            officer = credentials(client, "officer@example.com")
            page_one = client.get("/api/officer/loans", params={"status": "SUBMITTED", "page": 1, "page_size": 20}, headers=officer)
            page_two = client.get("/api/officer/loans", params={"status": "SUBMITTED", "page": 2, "page_size": 20}, headers=officer)
            assert page_one.json()["total"] == 100
            assert len(page_one.json()["items"]) == len(page_two.json()["items"]) == 20
            assert {item["id"] for item in page_one.json()["items"]}.isdisjoint({item["id"] for item in page_two.json()["items"]})
            exact = client.get("/api/officer/loans", params={"status": "SUBMITTED", "loan_id": page_one.json()["items"][0]["id"], "page": 1}, headers=officer)
            assert exact.json()["total"] == 1 and len(exact.json()["items"]) == 1
            empty = client.get("/api/officer/loans", params={"loan_id": 999999}, headers=officer)
            assert empty.json()["total"] == 0 and empty.json()["items"] == []

            def measure_p95() -> float:
                client.get("/api/officer/loans", params={"page_size": 100}, headers=officer)  # warm-up
                samples = []
                for _ in range(20):
                    started = time.perf_counter()
                    response = client.get("/api/officer/loans", params={"page_size": 100}, headers=officer)
                    samples.append(time.perf_counter() - started)
                    assert response.status_code == 200
                return sorted(samples)[18]

            index_name = "ix_loan_requests_status_created_at_id"
            with engine.begin() as connection:
                connection.exec_driver_sql(f"DROP INDEX IF EXISTS {index_name}")
            with TestSession() as db:
                baseline_plan = " | ".join(str(row[-1]) for row in db.execute(text(
                    "EXPLAIN QUERY PLAN SELECT id FROM loan_requests "
                    "WHERE status = :status ORDER BY created_at, id LIMIT 20"
                ), {"status": LoanStatus.SUBMITTED.value}).all())
            baseline_p95 = measure_p95()

            with engine.begin() as connection:
                connection.exec_driver_sql(
                    f"CREATE INDEX {index_name} ON loan_requests (status, created_at, id)"
                )
            with TestSession() as db:
                optimized_plan = " | ".join(str(row[-1]) for row in db.execute(text(
                    "EXPLAIN QUERY PLAN SELECT id FROM loan_requests "
                    "WHERE status = :status ORDER BY created_at, id LIMIT 20"
                ), {"status": LoanStatus.SUBMITTED.value}).all())
            optimized_p95 = measure_p95()
            print(f"local SQLite queue p95: {baseline_p95 * 1000:.2f} ms without target index -> {optimized_p95 * 1000:.2f} ms with composite index (20 requests, 100 rows)")
            print(f"queue plans: before [{baseline_plan}] -> after [{optimized_plan}]")
            assert "USE TEMP B-TREE FOR ORDER BY" in baseline_plan
            assert index_name in optimized_plan
            assert optimized_p95 < 1.0, f"local list p95 was {optimized_p95:.3f}s"
    finally:
        app.dependency_overrides.clear()


def test_request_logs_use_route_templates_and_hide_credentials(caplog) -> None:
    app.dependency_overrides[get_db] = override_db
    caplog.set_level(logging.INFO, logger="app.main")
    try:
        with TestClient(app) as client:
            client.post("/api/auth/login", json={"email": "private-test@example.com", "password": "never-log-this-secret"})
        assert "http_request method=POST path=/api/auth/login status=401 duration_ms=" in caplog.text
        assert "private-test@example.com" not in caplog.text
        assert "never-log-this-secret" not in caplog.text
    finally:
        app.dependency_overrides.clear()


def test_static_pages_metadata_private_routes_and_http_404() -> None:
    public = PROJECT_ROOT / "public"
    pages = {
        "index.html": ("صندوق قرض دانشجویی | درخواست و پیگیری وام", "درخواست"),
        "about.html": ("درباره صندوق قرض دانشجویی | مأموریت و اصول", "مأموریت"),
        "help.html": ("راهنمای درخواست وام دانشجویی | پرسش‌های متداول", "راهنمای"),
    }
    for file_name, (expected_title, expected_h1) in pages.items():
        content = (public / file_name).read_text(encoding="utf-8")
        assert f"<title>{expected_title}</title>" in content
        assert "name=\"description\"" in content
        assert "<h1" in content and expected_h1 in content
        assert "href=\"login.html\"" in content
        assert "rel=\"icon\"" in content
    assert "noindex,nofollow" in (public / "login.html").read_text(encoding="utf-8")
    assert "noindex,nofollow" in (public / "portal.html").read_text(encoding="utf-8")
    sitemap = (public / "sitemap.xml").read_text(encoding="utf-8")
    assert "about.html" in sitemap and "help.html" in sitemap
    assert "login.html" not in sitemap and "portal.html" not in sitemap

    class QuietHandler(SimpleHTTPRequestHandler):
        def __init__(self, *args, **kwargs):
            super().__init__(*args, directory=str(public), **kwargs)

        def log_message(self, _format, *_args):
            return

    server = ThreadingHTTPServer(("127.0.0.1", 0), QuietHandler)
    thread = Thread(target=server.serve_forever, daemon=True)
    thread.start()
    try:
        base = f"http://127.0.0.1:{server.server_port}"
        for file_name in ("index.html", "about.html", "help.html", "portal.js", "favicon.svg", "assets/Vazirmatn-Regular.ttf"):
            with urlopen(f"{base}/{file_name}", timeout=5) as response:
                assert response.status == 200
        with pytest.raises(HTTPError) as missing:
            urlopen(f"{base}/not-a-real-page", timeout=5)
        assert missing.value.code == 404
    finally:
        server.shutdown()
        server.server_close()
        thread.join(timeout=5)


def test_incremental_migration_adds_constraints_and_queue_indexes():
    migration_file = PROJECT_ROOT / "backend" / "alembic" / "versions" / "0002_integrity_and_queue_indexes.py"
    spec = importlib.util.spec_from_file_location("migration_0002_test", migration_file)
    migration = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(migration)
    test_engine = create_engine("sqlite://")
    try:
        with test_engine.begin() as connection:
            connection.exec_driver_sql("CREATE TABLE loan_requests (id INTEGER PRIMARY KEY, amount BIGINT NOT NULL, purpose TEXT NOT NULL, months_count INTEGER NOT NULL, status VARCHAR(32) NOT NULL, created_at DATETIME NOT NULL, updated_at DATETIME NOT NULL)")
            connection.exec_driver_sql("CREATE INDEX ix_loan_requests_status ON loan_requests(status)")
            connection.exec_driver_sql("CREATE TABLE guarantors (id INTEGER PRIMARY KEY, loan_request_id INTEGER NOT NULL, national_code VARCHAR(20) NOT NULL)")
            connection.exec_driver_sql("CREATE TABLE installments (id INTEGER PRIMARY KEY, loan_request_id INTEGER NOT NULL, due_date DATE NOT NULL)")
            connection.exec_driver_sql("INSERT INTO loan_requests VALUES (1, 1000000, 'دادهٔ ساختگی', 12, 'SUBMITTED', '2026-01-01', '2026-01-01')")
            connection.exec_driver_sql("INSERT INTO guarantors VALUES (1, 1, '0000000001'), (2, 1, '0000000001')")
            migration.op = Operations(MigrationContext.configure(connection))
            with pytest.raises(RuntimeError, match="duplicate guarantor per case=1"):
                migration.upgrade()
            assert "ix_loan_requests_status" in {row[1] for row in connection.exec_driver_sql("PRAGMA index_list('loan_requests')")}
            connection.exec_driver_sql("DELETE FROM guarantors WHERE id=2")
            migration.upgrade()
            index_names = {row[1] for row in connection.exec_driver_sql("PRAGMA index_list('loan_requests')")}
            assert "ix_loan_requests_status_created_at_id" in index_names
            assert "ix_loan_requests_status_updated_at_id" in index_names
            assert "ix_loan_requests_created_at_id" in index_names
            with pytest.raises(IntegrityError):
                connection.exec_driver_sql("INSERT INTO loan_requests VALUES (2, 0, 'نامعتبر', 12, 'SUBMITTED', '2026-01-01', '2026-01-01')")
            with pytest.raises(IntegrityError):
                connection.exec_driver_sql("INSERT INTO loan_requests VALUES (3, 1000000, 'نامعتبر', 61, 'SUBMITTED', '2026-01-01', '2026-01-01')")
            with pytest.raises(IntegrityError):
                connection.exec_driver_sql("INSERT INTO guarantors VALUES (3, 1, '0000000001')")
            connection.exec_driver_sql("INSERT INTO installments VALUES (1, 1, '2026-02-01')")
            with pytest.raises(IntegrityError):
                connection.exec_driver_sql("INSERT INTO installments VALUES (2, 1, '2026-02-01')")
    finally:
        test_engine.dispose()


def test_queue_query_plan_uses_composite_status_created_index() -> None:
    with TestSession() as db:
        plan = db.execute(text(
            "EXPLAIN QUERY PLAN SELECT id FROM loan_requests "
            "WHERE status = :status ORDER BY created_at, id LIMIT 20"
        ), {"status": LoanStatus.SUBMITTED.value}).all()
    plan_text = " | ".join(str(row[-1]) for row in plan)
    print(f"local SQLite queue query plan: {plan_text}")
    assert "ix_loan_requests_status_created_at_id" in plan_text


def test_synthetic_sqlite_backup_restores_loan_history_and_installments(tmp_path):
    source_path = tmp_path / "synthetic-source.sqlite"
    backup_path = tmp_path / "synthetic-restored.sqlite"
    source_engine = create_engine(f"sqlite:///{source_path}")
    Base.metadata.create_all(source_engine)
    SourceSession = sessionmaker(bind=source_engine, expire_on_commit=False)
    with SourceSession.begin() as db:
        applicant = User(
            name="متقاضی ساختگی",
            email="backup@example.com",
            password_hash=hash_password("synthetic-password"),
            role=UserRole.APPLICANT,
            credit_score=100,
            is_active=True,
        )
        db.add(applicant)
        db.flush()
        loan = LoanRequest(
            applicant=applicant,
            amount=1_000_001,
            purpose="آزمون بازیابی ساختگی",
            months_count=2,
            status=LoanStatus.PAID,
            created_at=datetime(2026, 1, 1),
            updated_at=datetime(2026, 1, 2),
            guarantors=[
                Guarantor(name="ضامن ساختگی ۱", national_code="0000000001"),
                Guarantor(name="ضامن ساختگی ۲", national_code="0000000002"),
            ],
            installments=[
                Installment(amount=500001, due_date=datetime(2026, 2, 1).date()),
                Installment(amount=500000, due_date=datetime(2026, 3, 1).date()),
            ],
            history=[
                StatusHistory(old_status=None, new_status=LoanStatus.SUBMITTED, note="ثبت ساختگی", changed_by=applicant.id, created_at=datetime(2026, 1, 1)),
                StatusHistory(old_status=LoanStatus.APPROVED, new_status=LoanStatus.PAID, note="پرداخت ساختگی", changed_by=applicant.id, created_at=datetime(2026, 1, 2)),
            ],
        )
        db.add(loan)
    source_engine.dispose()

    with sqlite3.connect(source_path) as source, sqlite3.connect(backup_path) as destination:
        source.backup(destination)

    restored_engine = create_engine(f"sqlite:///{backup_path}")
    try:
        with restored_engine.connect() as connection:
            assert connection.execute(text("SELECT COUNT(*) FROM users")).scalar_one() == 1
            assert connection.execute(text("SELECT amount, status FROM loan_requests")).one() == (1_000_001, "PAID")
            assert connection.execute(text("SELECT COUNT(*) FROM guarantors")).scalar_one() == 2
            assert connection.execute(text("SELECT COUNT(*) FROM status_history")).scalar_one() == 2
            assert connection.execute(text("SELECT SUM(amount) FROM installments")).scalar_one() == 1_000_001
    finally:
        restored_engine.dispose()
