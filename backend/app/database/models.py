"""Tablas del sistema.

``User`` y ``Device`` existen desde ahora (con un usuario local por defecto)
para que la gestión multiusuario y la autenticación puedan añadirse sin
migrar datos existentes.
"""
from __future__ import annotations

import uuid
from datetime import datetime, timezone

from sqlalchemy import JSON, DateTime, Float, ForeignKey, Integer, String
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.database.session import Base


def _uuid() -> str:
    return str(uuid.uuid4())


def _now() -> datetime:
    return datetime.now(timezone.utc)


class User(Base):
    __tablename__ = "users"
    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=_uuid)
    display_name: Mapped[str] = mapped_column(String(120), default="Usuario local")
    email: Mapped[str | None] = mapped_column(String(255), unique=True, nullable=True)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=_now)


class AthleteProfile(Base):
    """Deportista con cuenta (etapa 6, 2026-12-06).

    Cada deportista es un ``User`` (las sesiones ya guardan ``user_id``) más
    este perfil con sus credenciales y datos. Tabla nueva: las bases
    existentes no se migran ni pierden datos (``create_all`` solo la añade).
    Datos mínimos y con consentimiento explícito (``consent_at``).
    """

    __tablename__ = "athlete_profiles"
    user_id: Mapped[str] = mapped_column(ForeignKey("users.id"), primary_key=True)
    username: Mapped[str] = mapped_column(String(32), unique=True, index=True)
    password_hash: Mapped[str] = mapped_column(String(255))
    sex: Mapped[str | None] = mapped_column(String(1), nullable=True)  # "M" / "F"
    birth_year: Mapped[int | None] = mapped_column(Integer, nullable=True)
    body_weight_kg: Mapped[float | None] = mapped_column(Float, nullable=True)
    weight_class: Mapped[str | None] = mapped_column(String(16), nullable=True)
    consent_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=_now)
    updated_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=_now)

    user: Mapped[User] = relationship()


class AuthToken(Base):
    """Token de sesión de un deportista (se guarda solo su hash SHA-256)."""

    __tablename__ = "auth_tokens"
    token_hash: Mapped[str] = mapped_column(String(64), primary_key=True)
    user_id: Mapped[str] = mapped_column(ForeignKey("users.id"), index=True)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=_now)
    expires_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))


class Device(Base):
    __tablename__ = "devices"
    id: Mapped[str] = mapped_column(String(64), primary_key=True)
    platform: Mapped[str] = mapped_column(String(32), default="android")
    model: Mapped[str | None] = mapped_column(String(120), nullable=True)
    app_version: Mapped[str | None] = mapped_column(String(32), nullable=True)
    last_seen: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=_now)


class TrainingSession(Base):
    __tablename__ = "training_sessions"
    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=_uuid)
    user_id: Mapped[str | None] = mapped_column(ForeignKey("users.id"), nullable=True)
    device_id: Mapped[str | None] = mapped_column(ForeignKey("devices.id"), nullable=True)
    exercise: Mapped[str] = mapped_column(String(32))
    pose_backend: Mapped[str] = mapped_column(String(32))
    model_name: Mapped[str] = mapped_column(String(120))
    model_version: Mapped[str] = mapped_column(String(32))
    started_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=_now)
    ended_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    frames: Mapped[int] = mapped_column(Integer, default=0)
    mean_inference_ms: Mapped[float | None] = mapped_column(Float, nullable=True)
    summary: Mapped[dict | None] = mapped_column(JSON, nullable=True)
    recording_path: Mapped[str | None] = mapped_column(String(255), nullable=True)

    repetitions: Mapped[list[RepetitionRecord]] = relationship(
        back_populates="session", cascade="all, delete-orphan", order_by="RepetitionRecord.index"
    )


class RepetitionRecord(Base):
    __tablename__ = "repetitions"
    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    session_id: Mapped[str] = mapped_column(ForeignKey("training_sessions.id"))
    index: Mapped[int] = mapped_column(Integer)
    start_t: Mapped[float] = mapped_column(Float)
    end_t: Mapped[float] = mapped_column(Float)
    features: Mapped[dict] = mapped_column(JSON)
    rules: Mapped[list] = mapped_column(JSON)
    # Etiqueta manual del entrenador (criterio de referencia) para validación
    # y para entrenar modelos propios: p. ej. {"squat_depth": "no_cumple"}.
    reference_label: Mapped[dict | None] = mapped_column(JSON, nullable=True)

    session: Mapped[TrainingSession] = relationship(back_populates="repetitions")
