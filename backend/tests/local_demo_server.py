"""Run the browser UI against a disposable SQLite database, never project .env DB."""

from __future__ import annotations

import argparse
import json
import os
import secrets
import sys
import tempfile
from pathlib import Path

import uvicorn
from sqlalchemy import create_engine, select
from sqlalchemy.orm import sessionmaker

# Make the imported production engine point only at a dummy local schema. All
# API database dependencies below are overridden to the disposable SQLite file.
os.environ.update({
    "DATABASE_URL": "mysql+pymysql://demo_unused:demo_unused@127.0.0.1:3306/demo_never_used",
    "JWT_SECRET": secrets.token_urlsafe(40),
    "JWT_ALGORITHM": "HS256",
    "ACCESS_TOKEN_EXPIRE_MINUTES": "60",
    "CORS_ORIGINS": json.dumps(["http://127.0.0.1:5501"]),
    "CORS_ALLOW_ALL_ORIGINS": "false",
    "AUTO_ESCALATION_ENABLED": "false",
    "SCHEDULER_TIMEZONE": "Asia/Tehran",
    "APP_ENV": "development",
})

PROJECT_ROOT = Path(__file__).resolve().parents[2]
if str(PROJECT_ROOT) not in sys.path:
    sys.path.insert(0, str(PROJECT_ROOT))
if str(PROJECT_ROOT / "backend") not in sys.path:
    sys.path.insert(0, str(PROJECT_ROOT / "backend"))

from app.core.database import Base, get_db  # noqa: E402
from app.core.config import settings  # noqa: E402
from app.core.security import hash_password  # noqa: E402
from app.main import app  # noqa: E402
from app.models.user import User, UserRole  # noqa: E402


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--db", required=True, help="New SQLite file path under the OS temp directory")
    parser.add_argument("--port", type=int, default=8001)
    parser.add_argument("--reuse-existing", action="store_true", help="Reuse an existing disposable test DB after a process restart")
    args = parser.parse_args()

    db_path = Path(args.db).expanduser().resolve()
    temp_root = Path(tempfile.gettempdir()).resolve()
    if not db_path.is_relative_to(temp_root):
        raise SystemExit("Refusing to run: the demo SQLite database must be inside the OS temp directory.")
    if db_path.suffix.lower() not in {".sqlite", ".sqlite3", ".db"}:
        raise SystemExit("Refusing to run: use a SQLite database filename.")
    if db_path.exists() and not args.reuse_existing:
        raise SystemExit("Refusing to run: choose a new SQLite filename that does not already exist.")
    if not db_path.exists() and args.reuse_existing:
        raise SystemExit("Refusing to run: the requested SQLite database to reuse does not exist.")
    if not 1024 <= args.port <= 65535:
        raise SystemExit("Choose a non-privileged local test port.")

    demo_engine = create_engine(
        f"sqlite:///{db_path.as_posix()}",
        connect_args={"check_same_thread": False},
    )
    DemoSession = sessionmaker(bind=demo_engine, autoflush=False, expire_on_commit=False)
    Base.metadata.create_all(demo_engine)
    demo_password_hash = hash_password("DemoOnly-Use-123456")
    demo_users = [
        ("متقاضی نمونه", "demo-applicant@example.com", UserRole.APPLICANT, 120),
        ("متقاضی دوم نمونه", "demo-applicant2@example.com", UserRole.APPLICANT, 100),
        ("کارشناس نمونه", "demo-officer@example.com", UserRole.OFFICER, 100),
        ("مدیر نمونه", "demo-manager@example.com", UserRole.MANAGER, 100),
        ("گزارش‌گر نمونه", "demo-reporter@example.com", UserRole.REPORTER, 100),
    ]
    with DemoSession.begin() as db:
        for name, email, role, score in demo_users:
            if db.scalar(select(User.id).where(User.email == email)) is None:
                db.add(User(
                    name=name,
                    email=email,
                    password_hash=demo_password_hash,
                    role=role,
                    credit_score=score,
                    is_active=True,
                ))

    def get_demo_db():
        with DemoSession() as db:
            yield db

    app.dependency_overrides[get_db] = get_demo_db
    settings.AUTO_ESCALATION_ENABLED = False
    mode = "reused" if args.reuse_existing else "new disposable"
    print(f"{mode.capitalize()} SQLite UI test database: {db_path}", flush=True)
    print(f"Synthetic browser workflow API: http://127.0.0.1:{args.port}/api/health", flush=True)
    try:
        uvicorn.run(app, host="127.0.0.1", port=args.port, access_log=False, reload=False)
    finally:
        app.dependency_overrides.pop(get_db, None)
        demo_engine.dispose()


if __name__ == "__main__":
    main()
