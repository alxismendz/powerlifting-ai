"""Registro, verificación e inicio de sesión de deportistas.

Los rangos de validación de edad, estatura y peso solo descartan errores de
escritura; no son criterios biomecánicos ni de competencia.
"""
from __future__ import annotations

import logging
import re
from datetime import date, timedelta
from typing import Literal

from fastapi import APIRouter, Depends, HTTPException, status
from pydantic import BaseModel, Field, field_validator
from sqlalchemy import delete, func, select
from sqlalchemy.orm import Session

from app.core.config import get_settings
from app.core.security import (
    as_utc,
    burn_password_check,
    current_account,
    find_token,
    hash_password,
    issue_tokens,
    new_code,
    require_admin,
    revoke_all_tokens,
    sha256,
    utcnow,
    verify_password,
)
from app.database.models import (
    Account,
    AthleteProfile,
    AuthToken,
    BodyweightRecord,
    RepetitionRecord,
    SessionLoad,
    TrainingSession,
    User,
    VerificationCode,
)
from app.database.session import get_db
from app.services.email import EmailNotConfigured, send_code

log = logging.getLogger("app.auth")
router = APIRouter(prefix="/api/v1/auth", tags=["cuentas"])
admin_router = APIRouter(prefix="/api/v1/admin", tags=["administración"])

_EMAIL_RE = re.compile(r"^[^@\s]+@[^@\s]+\.[A-Za-z]{2,}$")
_PHONE_RE = re.compile(r"^\+?[0-9]{9,15}$")
_GENERIC_SENT = {"detail": "Si el correo está registrado, se envió un código."}


def _norm_email(v: str) -> str:
    v = v.strip().lower()
    if not _EMAIL_RE.match(v) or len(v) > 255:
        raise ValueError("Correo no válido")
    return v


def _check_password(v: str) -> str:
    if len(v) < 10 or len(v) > 128:
        raise ValueError("La contraseña debe tener entre 10 y 128 caracteres")
    if not (re.search(r"[A-Za-z]", v) and re.search(r"[0-9]", v)):
        raise ValueError("La contraseña debe combinar letras y números")
    return v


def _age(birth: date, today: date | None = None) -> int:
    today = today or date.today()
    return today.year - birth.year - ((today.month, today.day) < (birth.month, birth.day))


class ProfileIn(BaseModel):
    birth_date: date
    sex: Literal["F", "M"]
    height_cm: float = Field(ge=100, le=230)
    modality: Literal["raw", "equipado"] = "raw"
    club: str | None = Field(default=None, max_length=120)

    @field_validator("birth_date")
    @classmethod
    def plausible_age(cls, v: date) -> date:
        if not 10 <= _age(v) <= 100:
            raise ValueError("Fecha de nacimiento fuera de rango")
        return v


class RegisterIn(BaseModel):
    first_name: str = Field(min_length=1, max_length=80)
    last_name: str = Field(min_length=1, max_length=80)
    email: str
    phone: str | None = None
    password: str
    consent: bool = Field(description="Acepta el tratamiento de datos (obligatorio)")
    research_consent: bool = Field(default=False, description="Acepta uso anónimo en la investigación")
    profile: ProfileIn
    weight_kg: float = Field(ge=30, le=250)

    @field_validator("email")
    @classmethod
    def v_email(cls, v: str) -> str:
        return _norm_email(v)

    @field_validator("password")
    @classmethod
    def v_password(cls, v: str) -> str:
        return _check_password(v)

    @field_validator("first_name", "last_name")
    @classmethod
    def strip_names(cls, v: str) -> str:
        v = v.strip()
        if not v:
            raise ValueError("Campo obligatorio")
        return v

    @field_validator("phone")
    @classmethod
    def v_phone(cls, v: str | None) -> str | None:
        if v is None or not v.strip():
            return None
        v = re.sub(r"[\s-]", "", v)
        if not _PHONE_RE.match(v):
            raise ValueError("Teléfono no válido")
        return v


class EmailIn(BaseModel):
    email: str

    @field_validator("email")
    @classmethod
    def v_email(cls, v: str) -> str:
        return _norm_email(v)


class VerifyIn(EmailIn):
    code: str = Field(pattern=r"^[0-9]{6}$")


class LoginIn(EmailIn):
    password: str = Field(max_length=128)


class RefreshIn(BaseModel):
    refresh_token: str = Field(max_length=200)


class ResetIn(VerifyIn):
    new_password: str

    @field_validator("new_password")
    @classmethod
    def v_password(cls, v: str) -> str:
        return _check_password(v)


class DeleteIn(BaseModel):
    password: str = Field(max_length=128)


class WeightIn(BaseModel):
    weight_kg: float = Field(ge=30, le=250)


# --- Ayudantes ---------------------------------------------------------------------

def _account_by_email(db: Session, email: str) -> Account | None:
    return db.scalar(select(Account).where(Account.email == email))


def _send_new_code(db: Session, acc: Account, purpose: str) -> None:
    s = get_settings()
    now = utcnow()
    # Invalida códigos anteriores del mismo propósito.
    for old in db.scalars(select(VerificationCode).where(
            VerificationCode.user_id == acc.user_id, VerificationCode.purpose == purpose,
            VerificationCode.used_at.is_(None))):
        old.used_at = now
    code = new_code()
    db.add(VerificationCode(user_id=acc.user_id, purpose=purpose, code_hash=sha256(code),
                            expires_at=now + timedelta(minutes=s.verification_code_minutes)))
    db.commit()
    send_code(s, acc.email, purpose, code)


def _consume_code(db: Session, acc: Account | None, purpose: str, code: str) -> bool:
    if acc is None:
        return False
    s = get_settings()
    row = db.scalar(select(VerificationCode).where(
        VerificationCode.user_id == acc.user_id, VerificationCode.purpose == purpose,
        VerificationCode.used_at.is_(None)).order_by(VerificationCode.id.desc()).limit(1))
    if row is None or as_utc(row.expires_at) <= utcnow() or row.attempts >= s.verification_max_attempts:
        return False
    row.attempts += 1
    if row.code_hash != sha256(code):
        db.commit()
        return False
    row.used_at = utcnow()
    db.commit()
    return True


def _apply_admin_list(db: Session, acc: Account) -> None:
    admins = {e.strip().lower() for e in get_settings().admin_emails}
    if acc.email in admins and acc.role != "admin":
        acc.role = "admin"
        db.commit()


def _latest_weight(db: Session, user_id: str) -> BodyweightRecord | None:
    return db.scalar(select(BodyweightRecord).where(BodyweightRecord.user_id == user_id)
                     .order_by(BodyweightRecord.measured_at.desc()).limit(1))


def _me(db: Session, acc: Account) -> dict:
    p = db.get(AthleteProfile, acc.user_id)
    w = _latest_weight(db, acc.user_id)
    return {
        "id": acc.user_id, "first_name": acc.first_name, "last_name": acc.last_name,
        "email": acc.email, "phone": acc.phone, "role": acc.role,
        "email_verified": acc.email_verified_at is not None,
        "consent_version": acc.consent_version, "research_consent": acc.research_consent,
        "profile": None if p is None else {
            "birth_date": p.birth_date.isoformat(), "age": _age(p.birth_date), "sex": p.sex,
            "height_cm": p.height_cm, "modality": p.modality, "club": p.club,
        },
        "weight_kg": None if w is None else w.weight_kg,
        "weight_measured_at": None if w is None else as_utc(w.measured_at).isoformat(),
    }


# --- Endpoints ---------------------------------------------------------------------

@router.get("/consent", summary="Texto del consentimiento vigente")
def consent_text() -> dict:
    s = get_settings()
    return {
        "version": s.consent_version,
        "text": (
            f"{s.app_name} es un sistema académico de evaluación técnica de sentadilla, press de banca "
            "y peso muerto. Al registrarte autorizas el tratamiento de tus datos (nombre, contacto, "
            "fecha de nacimiento, sexo de competencia, estatura, peso, modalidad y resultados de tus "
            "análisis) con la única finalidad de darte retroalimentación técnica y llevar tu historial. "
            "Los datos se guardan en el equipo del responsable del sistema, protegidos con contraseña "
            "cifrada y conexión cifrada. Puedes consultar, corregir o eliminar tus datos en cualquier "
            "momento desde la aplicación, conforme a la Ley Orgánica de Protección de Datos Personales "
            "del Ecuador. El uso anónimo en la investigación de tesis es opcional y requiere una "
            "autorización aparte."
        ),
    }


@router.post("/register", status_code=status.HTTP_201_CREATED)
def register(body: RegisterIn, db: Session = Depends(get_db)) -> dict:
    s = get_settings()
    if not body.consent:
        raise HTTPException(422, "Debes aceptar el tratamiento de datos para registrarte")
    existing = _account_by_email(db, body.email)
    if existing is not None:
        if existing.email_verified_at is None:
            raise HTTPException(409, "Este correo ya inició un registro: verifica el código o pide uno nuevo")
        raise HTTPException(409, "Este correo ya está registrado")
    user = User(display_name=f"{body.first_name} {body.last_name}", email=body.email)
    db.add(user)
    db.flush()
    acc = Account(user_id=user.id, first_name=body.first_name, last_name=body.last_name,
                  email=body.email, phone=body.phone, password_hash=hash_password(body.password),
                  consent_version=s.consent_version, research_consent=body.research_consent)
    db.add(acc)
    db.add(AthleteProfile(user_id=user.id, **body.profile.model_dump()))
    db.add(BodyweightRecord(user_id=user.id, weight_kg=body.weight_kg))
    db.commit()
    _apply_admin_list(db, acc)
    try:
        _send_new_code(db, acc, "email")
    except EmailNotConfigured as exc:
        raise HTTPException(503, str(exc)) from exc
    except OSError:
        log.exception("No se pudo enviar el correo de verificación")
        raise HTTPException(502, "No se pudo enviar el correo; intenta reenviar el código") from None
    log.info("Registro nuevo %s (pendiente de verificación)", user.id)
    return {"id": user.id, "detail": "Te enviamos un código de 6 dígitos a tu correo."}


@router.post("/verify")
def verify(body: VerifyIn, db: Session = Depends(get_db)) -> dict:
    acc = _account_by_email(db, body.email)
    if not _consume_code(db, acc, "email", body.code):
        raise HTTPException(400, "Código incorrecto o vencido")
    acc.email_verified_at = utcnow()
    db.commit()
    return issue_tokens(db, acc.user_id)


@router.post("/resend-code")
def resend_code(body: EmailIn, db: Session = Depends(get_db)) -> dict:
    acc = _account_by_email(db, body.email)
    if acc is not None and acc.email_verified_at is None:
        try:
            _send_new_code(db, acc, "email")
        except (EmailNotConfigured, OSError):
            log.exception("No se pudo reenviar el código")
    return _GENERIC_SENT


@router.post("/login")
def login(body: LoginIn, db: Session = Depends(get_db)) -> dict:
    s = get_settings()
    acc = _account_by_email(db, body.email)
    bad = HTTPException(401, "Correo o contraseña incorrectos")
    if acc is None:
        burn_password_check(body.password)
        raise bad
    now = utcnow()
    if acc.locked_until is not None and as_utc(acc.locked_until) > now:
        raise HTTPException(429, "Demasiados intentos. Espera unos minutos e intenta de nuevo")
    if not verify_password(acc.password_hash, body.password):
        acc.failed_logins += 1
        if acc.failed_logins >= s.max_failed_logins:
            acc.locked_until = now + timedelta(minutes=s.lockout_minutes)
            acc.failed_logins = 0
        db.commit()
        raise bad
    acc.failed_logins, acc.locked_until = 0, None
    db.commit()
    if acc.email_verified_at is None:
        raise HTTPException(403, "Verifica tu correo antes de iniciar sesión")
    _apply_admin_list(db, acc)
    return issue_tokens(db, acc.user_id)


@router.post("/refresh")
def refresh(body: RefreshIn, db: Session = Depends(get_db)) -> dict:
    row = find_token(db, body.refresh_token, "refresh")
    if row is None:
        raise HTTPException(401, "Sesión vencida: inicia sesión de nuevo")
    row.revoked_at = utcnow()  # rotación: cada token de renovación sirve una sola vez
    db.commit()
    return issue_tokens(db, row.user_id)


@router.post("/logout")
def logout(acc: Account = Depends(current_account), db: Session = Depends(get_db)) -> dict:
    revoke_all_tokens(db, acc.user_id)
    return {"detail": "Sesión cerrada en todos los dispositivos"}


@router.post("/password/forgot")
def forgot_password(body: EmailIn, db: Session = Depends(get_db)) -> dict:
    acc = _account_by_email(db, body.email)
    if acc is not None and acc.email_verified_at is not None:
        try:
            _send_new_code(db, acc, "reset")
        except (EmailNotConfigured, OSError):
            log.exception("No se pudo enviar el código de restablecimiento")
    return _GENERIC_SENT


@router.post("/password/reset")
def reset_password(body: ResetIn, db: Session = Depends(get_db)) -> dict:
    acc = _account_by_email(db, body.email)
    if not _consume_code(db, acc, "reset", body.code):
        raise HTTPException(400, "Código incorrecto o vencido")
    acc.password_hash = hash_password(body.new_password)
    acc.failed_logins, acc.locked_until = 0, None
    db.commit()
    revoke_all_tokens(db, acc.user_id)
    return {"detail": "Contraseña actualizada. Inicia sesión de nuevo"}


@router.get("/me")
def me(acc: Account = Depends(current_account), db: Session = Depends(get_db)) -> dict:
    return _me(db, acc)


@router.put("/me/profile")
def update_profile(body: ProfileIn, acc: Account = Depends(current_account), db: Session = Depends(get_db)) -> dict:
    p = db.get(AthleteProfile, acc.user_id)
    if p is None:
        db.add(AthleteProfile(user_id=acc.user_id, **body.model_dump()))
    else:
        for k, v in body.model_dump().items():
            setattr(p, k, v)
    db.commit()
    return _me(db, acc)


@router.post("/me/weight")
def add_weight(body: WeightIn, acc: Account = Depends(current_account), db: Session = Depends(get_db)) -> dict:
    db.add(BodyweightRecord(user_id=acc.user_id, weight_kg=body.weight_kg))
    db.commit()
    return _me(db, acc)


@router.delete("/me")
def delete_me(body: DeleteIn, acc: Account = Depends(current_account), db: Session = Depends(get_db)) -> dict:
    """Derecho de eliminación (LOPDP): borra la cuenta, el perfil, sus sesiones y el peso de cada una."""
    if not verify_password(acc.password_hash, body.password):
        raise HTTPException(401, "Contraseña incorrecta")
    uid = acc.user_id
    session_ids = select(TrainingSession.id).where(TrainingSession.user_id == uid)
    db.execute(delete(SessionLoad).where(SessionLoad.session_id.in_(session_ids)))
    db.execute(delete(RepetitionRecord).where(RepetitionRecord.session_id.in_(session_ids)))
    db.execute(delete(TrainingSession).where(TrainingSession.user_id == uid))
    for model in (AuthToken, VerificationCode, BodyweightRecord):
        db.execute(delete(model).where(model.user_id == uid))
    db.execute(delete(AthleteProfile).where(AthleteProfile.user_id == uid))
    db.execute(delete(Account).where(Account.user_id == uid))
    db.execute(delete(User).where(User.id == uid))
    db.commit()
    log.info("Cuenta %s eliminada a pedido del titular", uid)
    return {"detail": "Tu cuenta y tus datos fueron eliminados"}


@admin_router.get("/athletes")
def list_athletes(_: Account = Depends(require_admin), db: Session = Depends(get_db)) -> list[dict]:
    counts = dict(db.execute(select(TrainingSession.user_id, func.count()).group_by(TrainingSession.user_id)).all())
    out = []
    for acc in db.scalars(select(Account).order_by(Account.last_name, Account.first_name)):
        d = _me(db, acc)
        d["sessions"] = counts.get(acc.user_id, 0)
        d["registered_at"] = as_utc(acc.created_at).isoformat()
        out.append(d)
    return out
