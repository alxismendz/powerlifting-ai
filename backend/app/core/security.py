"""Autenticación del sistema.

Dos modos (``AUTH_MODE``):

- ``off``: comportamiento de la etapa local. Si ``API_TOKEN`` está vacío no se
  exige autenticación; si tiene valor, se exige ese token compartido.
- ``users``: cada deportista tiene cuenta. Las contraseñas se guardan con
  Argon2id y las sesiones usan tokens opacos aleatorios (acceso de corta
  duración y renovación revocable); en la base solo se guarda su SHA-256.

Los endpoints dependen de las funciones de este módulo, no del modo.
"""
from __future__ import annotations

import hashlib
import hmac
import secrets
from dataclasses import dataclass
from datetime import datetime, timedelta, timezone

from argon2 import PasswordHasher
from argon2.exceptions import InvalidHashError, VerificationError
from fastapi import Depends, Header, HTTPException, status
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.core.config import get_settings
from app.database.models import Account, AuthToken
from app.database.session import get_db

_hasher = PasswordHasher()  # Argon2id con los parámetros recomendados por la biblioteca


def utcnow() -> datetime:
    return datetime.now(timezone.utc)


def as_utc(dt: datetime | None) -> datetime | None:
    """SQLite devuelve fechas sin zona horaria: se interpretan como UTC."""
    if dt is None or dt.tzinfo is not None:
        return dt
    return dt.replace(tzinfo=timezone.utc)


# --- Contraseñas -----------------------------------------------------------------

def hash_password(password: str) -> str:
    return _hasher.hash(password)


def verify_password(password_hash: str, password: str) -> bool:
    try:
        return _hasher.verify(password_hash, password)
    except (VerificationError, InvalidHashError):
        return False


# Para igualar el tiempo de respuesta cuando el correo no existe.
_DUMMY_HASH = _hasher.hash(secrets.token_urlsafe(16))


def burn_password_check(password: str) -> None:
    verify_password(_DUMMY_HASH, password)


def sha256(value: str) -> str:
    return hashlib.sha256(value.encode("utf-8")).hexdigest()


def new_code() -> str:
    return f"{secrets.randbelow(1_000_000):06d}"


# --- Tokens ----------------------------------------------------------------------

def issue_tokens(db: Session, user_id: str) -> dict:
    s = get_settings()
    now = utcnow()
    access, refresh = secrets.token_urlsafe(32), secrets.token_urlsafe(48)
    db.add_all([
        AuthToken(user_id=user_id, kind="access", token_hash=sha256(access),
                  expires_at=now + timedelta(minutes=s.access_token_minutes)),
        AuthToken(user_id=user_id, kind="refresh", token_hash=sha256(refresh),
                  expires_at=now + timedelta(days=s.refresh_token_days)),
    ])
    db.commit()
    return {
        "access_token": access, "refresh_token": refresh, "token_type": "bearer",
        "expires_in": s.access_token_minutes * 60,
    }


def find_token(db: Session, token: str, kind: str) -> AuthToken | None:
    row = db.scalar(select(AuthToken).where(AuthToken.token_hash == sha256(token), AuthToken.kind == kind))
    if row is None or row.revoked_at is not None or as_utc(row.expires_at) <= utcnow():
        return None
    return row


def revoke_all_tokens(db: Session, user_id: str) -> None:
    now = utcnow()
    for row in db.scalars(select(AuthToken).where(AuthToken.user_id == user_id, AuthToken.revoked_at.is_(None))):
        row.revoked_at = now
    db.commit()


def account_for_access_token(db: Session, token: str | None) -> Account | None:
    if not token:
        return None
    row = find_token(db, token, "access")
    if row is None:
        return None
    acc = db.get(Account, row.user_id)
    if acc is None or acc.email_verified_at is None:
        return None
    return acc


# --- Dependencias para los endpoints -------------------------------------------------

def token_is_valid(token: str | None) -> bool:
    """Token compartido del modo ``off``."""
    expected = get_settings().api_token
    if not expected:
        return True
    return token is not None and hmac.compare_digest(token, expected)


async def require_api_key(x_api_key: str | None = Header(default=None)) -> None:
    if not token_is_valid(x_api_key):
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Token inválido")


def _bearer(authorization: str | None) -> str | None:
    if authorization and authorization.lower().startswith("bearer "):
        return authorization[7:].strip()
    return None


def current_account(
    authorization: str | None = Header(default=None), db: Session = Depends(get_db)
) -> Account:
    acc = account_for_access_token(db, _bearer(authorization))
    if acc is None:
        raise HTTPException(status.HTTP_401_UNAUTHORIZED, "Sesión no válida o vencida",
                            headers={"WWW-Authenticate": "Bearer"})
    return acc


def require_admin(acc: Account = Depends(current_account)) -> Account:
    if acc.role != "admin":
        raise HTTPException(status.HTTP_403_FORBIDDEN, "Solo el administrador puede ver esto")
    return acc


@dataclass
class Viewer:
    """Quién consulta datos de sesiones. ``user_id`` None = puede ver todo."""

    user_id: str | None
    is_admin: bool
    # Cuenta de quien consulta (también para el administrador); None sin cuentas.
    own_user_id: str | None = None


def session_viewer(
    authorization: str | None = Header(default=None),
    x_api_key: str | None = Header(default=None),
    db: Session = Depends(get_db),
) -> Viewer:
    if get_settings().auth_mode == "off":
        if not token_is_valid(x_api_key):
            raise HTTPException(status.HTTP_401_UNAUTHORIZED, "Token inválido")
        return Viewer(user_id=None, is_admin=True)
    acc = current_account(authorization, db)
    if acc.role == "admin":
        return Viewer(user_id=None, is_admin=True, own_user_id=acc.user_id)
    return Viewer(user_id=acc.user_id, is_admin=False, own_user_id=acc.user_id)
