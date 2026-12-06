"""Acceso a datos (patrón repositorio).

Los servicios usan estas funciones en lugar de escribir consultas, de modo
que cambiar el motor de base de datos no afecta a la lógica de negocio.
"""
from __future__ import annotations

from datetime import datetime, timedelta, timezone

from sqlalchemy import delete, func, select
from sqlalchemy.orm import Session, selectinload

from app.core.passwords import hash_password, new_token, token_hash, verify_password
from app.database.models import AthleteProfile, AuthToken, Device, RepetitionRecord, TrainingSession, User

TOKEN_DAYS = 30


def get_or_create_local_user(db: Session) -> User:
    """Usuario de las sesiones sin cuenta (anterior a los deportistas)."""
    has_profile = select(AthleteProfile.user_id).where(AthleteProfile.user_id == User.id).exists()
    user = db.scalar(select(User).where(User.email.is_(None), ~has_profile)
                     .order_by(User.created_at).limit(1))
    if user is None:
        user = User()
        db.add(user)
        db.commit()
    return user


def upsert_device(db: Session, device_id: str, platform: str, model: str | None, app_version: str | None) -> Device:
    dev = db.get(Device, device_id)
    if dev is None:
        dev = Device(id=device_id, platform=platform)
        db.add(dev)
    dev.model, dev.app_version, dev.last_seen = model, app_version, datetime.now(timezone.utc)
    db.commit()
    return dev


def create_session(db: Session, **fields) -> TrainingSession:
    s = TrainingSession(**fields)
    db.add(s)
    db.commit()
    return s


def add_repetition(db: Session, session_id: str, rep: dict) -> None:
    db.add(RepetitionRecord(
        session_id=session_id, index=rep["index"], start_t=rep["start_t"], end_t=rep["end_t"],
        features=rep["features"], rules=rep["rules"],
    ))
    db.commit()


def close_session(db: Session, session_id: str, frames: int, mean_inference_ms: float | None, summary: dict) -> None:
    s = db.get(TrainingSession, session_id)
    if s is None:
        return
    s.ended_at = datetime.now(timezone.utc)
    s.frames, s.mean_inference_ms, s.summary = frames, mean_inference_ms, summary
    db.commit()


def list_sessions(db: Session, limit: int = 50, user_id: str | None = None) -> list[TrainingSession]:
    q = select(TrainingSession)
    if user_id is not None:
        q = q.where(TrainingSession.user_id == user_id)
    return list(db.scalars(q.order_by(TrainingSession.started_at.desc()).limit(limit)))


# --- Deportistas ------------------------------------------------------------
def get_profile_by_username(db: Session, username: str) -> AthleteProfile | None:
    return db.scalar(select(AthleteProfile).where(AthleteProfile.username == username.lower()))


def create_athlete(db: Session, username: str, password: str, display_name: str, **fields) -> AthleteProfile:
    user = User(display_name=display_name)
    db.add(user)
    db.flush()
    profile = AthleteProfile(user_id=user.id, username=username.lower(),
                             password_hash=hash_password(password), **fields)
    db.add(profile)
    db.commit()
    return profile


def authenticate(db: Session, username: str, password: str) -> AthleteProfile | None:
    profile = get_profile_by_username(db, username)
    if profile is None:
        verify_password(password, hash_password("x"))  # mismo tiempo exista o no la cuenta
        return None
    return profile if verify_password(password, profile.password_hash) else None


def issue_token(db: Session, user_id: str) -> str:
    token = new_token()
    now = datetime.now(timezone.utc)
    db.execute(delete(AuthToken).where(AuthToken.expires_at < now))
    db.add(AuthToken(token_hash=token_hash(token), user_id=user_id, created_at=now,
                     expires_at=now + timedelta(days=TOKEN_DAYS)))
    db.commit()
    return token


def profile_for_token(db: Session, token: str) -> AthleteProfile | None:
    row = db.get(AuthToken, token_hash(token))
    if row is None:
        return None
    expires = row.expires_at if row.expires_at.tzinfo else row.expires_at.replace(tzinfo=timezone.utc)
    if expires < datetime.now(timezone.utc):
        return None
    return db.get(AthleteProfile, row.user_id)


def revoke_token(db: Session, token: str) -> None:
    db.execute(delete(AuthToken).where(AuthToken.token_hash == token_hash(token)))
    db.commit()


def update_profile(db: Session, profile: AthleteProfile, display_name: str | None = None,
                   password: str | None = None, **fields) -> AthleteProfile:
    if display_name is not None:
        profile.user.display_name = display_name
    if password is not None:
        profile.password_hash = hash_password(password)
        db.execute(delete(AuthToken).where(AuthToken.user_id == profile.user_id))
    for k, v in fields.items():
        setattr(profile, k, v)
    profile.updated_at = datetime.now(timezone.utc)
    db.commit()
    return profile


def session_count(db: Session, user_id: str) -> int:
    return db.scalar(select(func.count()).select_from(TrainingSession)
                     .where(TrainingSession.user_id == user_id)) or 0


def get_session(db: Session, session_id: str) -> TrainingSession | None:
    return db.scalar(
        select(TrainingSession).options(selectinload(TrainingSession.repetitions))
        .where(TrainingSession.id == session_id)
    )


def set_reference_label(db: Session, rep_id: int, label: dict) -> RepetitionRecord | None:
    rep = db.get(RepetitionRecord, rep_id)
    if rep is None:
        return None
    rep.reference_label = label
    db.commit()
    return rep
