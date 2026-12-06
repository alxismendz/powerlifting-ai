"""Acceso a datos (patrón repositorio).

Los servicios usan estas funciones en lugar de escribir consultas, de modo
que cambiar el motor de base de datos no afecta a la lógica de negocio.
"""
from __future__ import annotations

from datetime import datetime, timezone

from sqlalchemy import select
from sqlalchemy.orm import Session, selectinload

from app.database.models import Device, RepetitionRecord, TrainingSession, User


def get_or_create_local_user(db: Session) -> User:
    user = db.scalar(select(User).where(User.email.is_(None)).limit(1))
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
