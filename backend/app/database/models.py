"""Tablas del sistema.

``User`` y ``Device`` existen desde ahora (con un usuario local por defecto)
para que la gestión multiusuario y la autenticación puedan añadirse sin
migrar datos existentes.
"""
from __future__ import annotations

import uuid
from datetime import date, datetime, timezone

from sqlalchemy import JSON, Boolean, Date, DateTime, Float, ForeignKey, Integer, String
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


# --- Cuentas de deportistas (registro, verificación e inicio de sesión) -------
# Tablas nuevas, sin modificar las existentes: ``create_all`` las añade a una
# base ya creada sin migrar datos. ``users`` sigue siendo la identidad a la que
# apuntan las sesiones; ``accounts`` guarda las credenciales de quien se
# registró. El "Usuario local" de las sesiones anteriores no tiene cuenta.


class Account(Base):
    __tablename__ = "accounts"
    user_id: Mapped[str] = mapped_column(ForeignKey("users.id"), primary_key=True)
    first_name: Mapped[str] = mapped_column(String(80))
    last_name: Mapped[str] = mapped_column(String(80))
    email: Mapped[str] = mapped_column(String(255), unique=True, index=True)
    phone: Mapped[str | None] = mapped_column(String(20), nullable=True)
    # Hash Argon2id (incluye sal y parámetros). Nunca la contraseña.
    password_hash: Mapped[str] = mapped_column(String(255))
    role: Mapped[str] = mapped_column(String(16), default="athlete")  # athlete | admin
    email_verified_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    # Consentimiento informado (LOPDP): versión del texto aceptado y fecha.
    consent_version: Mapped[str] = mapped_column(String(32))
    consent_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=_now)
    research_consent: Mapped[bool] = mapped_column(Boolean, default=False)
    failed_logins: Mapped[int] = mapped_column(Integer, default=0)
    locked_until: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=_now)


class AthleteProfile(Base):
    """Datos de competencia que declara el deportista.

    La categoría de peso y de edad NO se guardan: dependen de la edición del
    reglamento IPF que se adopte y se calcularán a partir de estos datos.
    """

    __tablename__ = "competition_profiles"
    user_id: Mapped[str] = mapped_column(ForeignKey("users.id"), primary_key=True)
    birth_date: Mapped[date] = mapped_column(Date)
    sex: Mapped[str] = mapped_column(String(1))  # F | M (división de competencia)
    height_cm: Mapped[float] = mapped_column(Float)
    modality: Mapped[str] = mapped_column(String(16), default="raw")  # raw | equipado
    club: Mapped[str | None] = mapped_column(String(120), nullable=True)
    updated_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=_now, onupdate=_now)


class BodyweightRecord(Base):
    """Peso corporal con fecha: cambia en el tiempo, por eso es un historial."""

    __tablename__ = "bodyweights"
    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    user_id: Mapped[str] = mapped_column(ForeignKey("users.id"), index=True)
    weight_kg: Mapped[float] = mapped_column(Float)
    measured_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=_now)


class AuthToken(Base):
    """Tokens opacos de acceso y renovación. Solo se guarda su SHA-256."""

    __tablename__ = "account_tokens"
    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    user_id: Mapped[str] = mapped_column(ForeignKey("users.id"), index=True)
    kind: Mapped[str] = mapped_column(String(8))  # access | refresh
    token_hash: Mapped[str] = mapped_column(String(64), unique=True, index=True)
    expires_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    revoked_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=_now)


class VerificationCode(Base):
    """Código de un solo uso (verificar correo o restablecer contraseña)."""

    __tablename__ = "verification_codes"
    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    user_id: Mapped[str] = mapped_column(ForeignKey("users.id"), index=True)
    purpose: Mapped[str] = mapped_column(String(16))  # email | reset
    code_hash: Mapped[str] = mapped_column(String(64))
    expires_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    attempts: Mapped[int] = mapped_column(Integer, default=0)
    used_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=_now)


# --- Peso de cada sesión (complemento, fuera del alcance de la tesis) ---------
# Tabla nueva e independiente: no modifica ninguna existente. ``create_all`` la
# añade a una base ya creada sin tocar los datos que ya hay.


class SessionLoad(Base):
    """Peso de la barra con el que el deportista hizo la serie de una sesión.

    Las repeticiones salen del conteo de la sesión; el deportista puede
    corregirlas si el contador (experimental) se saltó alguna.
    """

    __tablename__ = "session_loads"
    session_id: Mapped[str] = mapped_column(ForeignKey("training_sessions.id"), primary_key=True)
    user_id: Mapped[str | None] = mapped_column(ForeignKey("users.id"), index=True, nullable=True)
    weight_kg: Mapped[float] = mapped_column(Float)
    reps: Mapped[int | None] = mapped_column(Integer, nullable=True)  # None = las contadas
    rpe: Mapped[float | None] = mapped_column(Float, nullable=True)
    notes: Mapped[str | None] = mapped_column(String(200), nullable=True)
    updated_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=_now, onupdate=_now)
