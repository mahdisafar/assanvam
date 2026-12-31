from datetime import datetime, timedelta, timezone
from typing import Any

from jose import JWTError, jwt
from passlib.context import CryptContext

from ..models.user import UserRole
from .config import settings

pwd_context = CryptContext(schemes=["bcrypt"], deprecated="auto")


def hash_password(password: str) -> str:
    return pwd_context.hash(password)


def verify_password(plain_password: str, password_hash: str) -> bool:
    try:
        return pwd_context.verify(plain_password, password_hash)
    except (TypeError, ValueError):
        return False


def create_access_token(
    subject: str | int,
    role: UserRole | str,
    expires_delta: timedelta | None = None,
) -> str:
    role_value = role.value if isinstance(role, UserRole) else str(role)
    if role_value not in {item.value for item in UserRole}:
        raise ValueError("Invalid token role.")

    now = datetime.now(timezone.utc).replace(tzinfo=None)
    expiration = now + (
        expires_delta
        if expires_delta is not None
        else timedelta(minutes=settings.ACCESS_TOKEN_EXPIRE_MINUTES)
    )
    claims: dict[str, Any] = {
        "sub": str(subject),
        "role": role_value,
        "iat": now,
        "exp": expiration,
    }
    return jwt.encode(
        claims,
        settings.JWT_SECRET.get_secret_value(),
        algorithm=settings.JWT_ALGORITHM,
    )


def decode_access_token(token: str) -> tuple[int, UserRole]:
    payload = jwt.decode(
        token,
        settings.JWT_SECRET.get_secret_value(),
        algorithms=[settings.JWT_ALGORITHM],
        options={"require_exp": True, "require_sub": True},
    )
    subject = payload.get("sub")
    role_value = payload.get("role")
    if not isinstance(subject, str) or not subject.isdigit() or int(subject) <= 0:
        raise JWTError("Invalid token subject.")
    if not isinstance(role_value, str):
        raise JWTError("Invalid token role.")
    try:
        role = UserRole(role_value)
    except ValueError as exc:
        raise JWTError("Invalid token role.") from exc
    return int(subject), role
