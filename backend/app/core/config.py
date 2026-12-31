from functools import lru_cache
from pathlib import Path
from typing import Any

from pydantic import Field, SecretStr, field_validator
from pydantic_settings import BaseSettings, SettingsConfigDict
from pytz import UnknownTimeZoneError, timezone

PROJECT_ROOT = Path(__file__).resolve().parents[3]
BACKEND_ROOT = Path(__file__).resolve().parents[2]


class Settings(BaseSettings):
    model_config = SettingsConfigDict(
        env_file=str(PROJECT_ROOT / ".env"),
        env_file_encoding="utf-8",
        case_sensitive=True,
        extra="ignore",
    )

    DATABASE_URL: str
    JWT_SECRET: SecretStr
    SEED_PASSWORD: SecretStr | None = None
    JWT_ALGORITHM: str = "HS256"
    ACCESS_TOKEN_EXPIRE_MINUTES: int = Field(default=720, gt=0, le=10080)
    CORS_ORIGINS: list[str] = Field(
        default_factory=lambda: [
            "http://127.0.0.1:8080",
            "http://localhost:8080",
            "http://127.0.0.1:5500",
            "http://localhost:5500",
        ]
    )
    CORS_ALLOW_ALL_ORIGINS: bool = False
    AUTO_ESCALATION_ENABLED: bool = True
    SCHEDULER_TIMEZONE: str = "Asia/Tehran"
    APP_ENV: str = "development"

    @field_validator("DATABASE_URL")
    @classmethod
    def validate_database_url(cls, value: str) -> str:
        value = value.strip()
        if not value.startswith("mysql+pymysql://"):
            raise ValueError("DATABASE_URL must use the mysql+pymysql:// driver.")
        return value

    @field_validator("JWT_SECRET")
    @classmethod
    def validate_jwt_secret(cls, value: SecretStr) -> SecretStr:
        secret = value.get_secret_value()
        if len(secret) < 32:
            raise ValueError("JWT_SECRET must contain at least 32 characters.")
        if secret.lower().startswith("replace-with"):
            raise ValueError("Replace the placeholder JWT_SECRET in the .env file.")
        return value

    @field_validator("SEED_PASSWORD")
    @classmethod
    def validate_seed_password(cls, value: SecretStr | None) -> SecretStr | None:
        if value is None:
            return None
        secret = value.get_secret_value()
        if len(secret) < 16:
            raise ValueError("SEED_PASSWORD must contain at least 16 characters.")
        if secret.lower().startswith("replace-with"):
            raise ValueError("Replace the placeholder SEED_PASSWORD in the .env file.")
        return value

    @field_validator("JWT_ALGORITHM")
    @classmethod
    def validate_jwt_algorithm(cls, value: str) -> str:
        value = value.strip().upper()
        if value not in {"HS256", "HS384", "HS512"}:
            raise ValueError("JWT_ALGORITHM must be HS256, HS384, or HS512.")
        return value

    @field_validator("CORS_ORIGINS", mode="before")
    @classmethod
    def parse_cors_origins(cls, value: Any) -> Any:
        if isinstance(value, str):
            stripped = value.strip()
            if not stripped:
                return []
            if stripped.startswith("["):
                import json

                try:
                    return json.loads(stripped)
                except json.JSONDecodeError as exc:
                    raise ValueError("CORS_ORIGINS must be a JSON array or comma-separated URLs.") from exc
            return [origin.strip() for origin in stripped.split(",") if origin.strip()]
        return value

    @field_validator("CORS_ORIGINS")
    @classmethod
    def validate_cors_origins(cls, value: list[str]) -> list[str]:
        origins: list[str] = []
        for origin in value:
            if not isinstance(origin, str) or not origin.strip():
                raise ValueError("Every CORS origin must be a nonempty URL.")
            origin = origin.strip().rstrip("/")
            if origin == "*":
                raise ValueError("Wildcard CORS origins are not allowed.")
            if origin not in origins:
                origins.append(origin)
        return origins

    @field_validator("SCHEDULER_TIMEZONE")
    @classmethod
    def validate_timezone(cls, value: str) -> str:
        try:
            timezone(value)
        except UnknownTimeZoneError as exc:
            raise ValueError("SCHEDULER_TIMEZONE is not a valid IANA timezone.") from exc
        return value


@lru_cache
def get_settings() -> Settings:
    return Settings()


settings = Settings()
