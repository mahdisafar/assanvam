import pytest
from pydantic import ValidationError

from backend.app.core.config import Settings, settings
from backend.app.models.user import User, UserRole
from database.seed import ensure_user


class EmptySeedDatabase:
    def __init__(self, user=None):
        self.user = user
        self.added = None
        self.flushed = False

    def scalar(self, _statement):
        return self.user

    def add(self, user):
        self.added = user

    def flush(self):
        self.flushed = True


def test_seed_password_requires_at_least_sixteen_characters():
    with pytest.raises(ValidationError, match="SEED_PASSWORD must contain at least 16 characters"):
        Settings(
            _env_file=None,
            DATABASE_URL="mysql+pymysql://test:unused@127.0.0.1/test",
            JWT_SECRET="x" * 40,
            SEED_PASSWORD="short",
        )


def test_seed_refuses_to_create_an_account_without_configured_password(monkeypatch):
    monkeypatch.setattr(settings, "SEED_PASSWORD", None)
    db = EmptySeedDatabase()

    with pytest.raises(RuntimeError, match="Set a strong SEED_PASSWORD"):
        ensure_user(
            db,
            name="Synthetic applicant",
            email="applicant@example.com",
            role=UserRole.APPLICANT,
            credit_score=120,
        )

    assert db.added is None
    assert not db.flushed


def test_existing_seed_account_does_not_need_password_or_get_reset(monkeypatch):
    monkeypatch.setattr(settings, "SEED_PASSWORD", None)
    existing = User(
        name="Synthetic applicant",
        email="applicant@example.com",
        password_hash="existing-hash",
        role=UserRole.APPLICANT,
        credit_score=120,
        is_active=True,
    )
    db = EmptySeedDatabase(existing)

    result = ensure_user(
        db,
        name="Synthetic applicant",
        email="applicant@example.com",
        role=UserRole.APPLICANT,
        credit_score=120,
    )

    assert result is existing
    assert result.password_hash == "existing-hash"
    assert db.flushed
