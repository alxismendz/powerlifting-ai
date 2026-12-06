"""Deportistas: registro, inicio de sesión, perfil e historial propio.

Autenticación por token de sesión (``Authorization: Bearer <token>``), que la
app obtiene al registrarse o iniciar sesión. Es independiente de ``API_TOKEN``
(clave del servidor, opcional), que sigue protegiendo los endpoints generales.

Las sesiones de análisis se asocian al deportista enviando ``auth_token`` en
el mensaje ``start`` del WebSocket (ver ``protocol.py``).
"""
from __future__ import annotations

import re
import threading
import time
from typing import Any, Literal

from fastapi import APIRouter, Depends, Header, HTTPException, Request, status
from pydantic import BaseModel, Field, field_validator
from sqlalchemy.orm import Session

from app.database import repositories as repo
from app.database.models import AthleteProfile
from app.database.session import get_db

router = APIRouter(prefix="/api/v1", tags=["deportistas"])

_USERNAME = re.compile(r"^[a-z0-9._-]{3,32}$")
MIN_PASSWORD = 6

# Freno de fuerza bruta: 5 intentos fallidos por usuario y dirección -> 60 s.
_MAX_FAILS, _LOCK_S = 5, 60.0
_fails: dict[tuple[str, str], tuple[int, float]] = {}
_fails_lock = threading.Lock()


def _check_lock(key: tuple[str, str]) -> None:
    with _fails_lock:
        n, since = _fails.get(key, (0, 0.0))
        if n >= _MAX_FAILS and time.monotonic() - since < _LOCK_S:
            raise HTTPException(status.HTTP_429_TOO_MANY_REQUESTS,
                                "Demasiados intentos. Espera un minuto e inténtalo de nuevo.")


def _register_fail(key: tuple[str, str]) -> None:
    with _fails_lock:
        n, since = _fails.get(key, (0, 0.0))
        if n >= _MAX_FAILS and time.monotonic() - since >= _LOCK_S:
            n = 0
        _fails[key] = (n + 1, time.monotonic())


class ProfileFields(BaseModel):
    display_name: str | None = Field(default=None, min_length=1, max_length=120)
    sex: Literal["M", "F"] | None = None
    birth_year: int | None = Field(default=None, ge=1900, le=2100)
    body_weight_kg: float | None = Field(default=None, gt=20, lt=400)
    weight_class: str | None = Field(default=None, max_length=16)

    @field_validator("display_name")
    @classmethod
    def _strip(cls, v: str | None) -> str | None:
        return v.strip() if v is not None else v


class RegisterBody(ProfileFields):
    username: str
    password: str = Field(min_length=MIN_PASSWORD, max_length=128)
    display_name: str = Field(min_length=1, max_length=120)
    consent: bool

    @field_validator("username")
    @classmethod
    def _username(cls, v: str) -> str:
        v = v.strip().lower()
        if not _USERNAME.match(v):
            raise ValueError("3 a 32 caracteres: letras minúsculas, números, punto, guion o guion bajo")
        return v


class LoginBody(BaseModel):
    username: str = Field(max_length=64)
    password: str = Field(max_length=128)


class UpdateBody(ProfileFields):
    password: str | None = Field(default=None, min_length=MIN_PASSWORD, max_length=128)
    current_password: str | None = Field(default=None, max_length=128)


def profile_dict(p: AthleteProfile, db: Session | None = None) -> dict[str, Any]:
    d: dict[str, Any] = {
        "id": p.user_id, "username": p.username, "display_name": p.user.display_name,
        "sex": p.sex, "birth_year": p.birth_year, "body_weight_kg": p.body_weight_kg,
        "weight_class": p.weight_class, "consent_at": p.consent_at, "created_at": p.user.created_at,
    }
    if db is not None:
        d["sessions"] = repo.session_count(db, p.user_id)
    return d


def _bearer(authorization: str | None) -> str | None:
    if authorization and authorization.lower().startswith("bearer "):
        return authorization[7:].strip() or None
    return None


def current_athlete(authorization: str | None = Header(default=None),
                    db: Session = Depends(get_db)) -> AthleteProfile:
    token = _bearer(authorization)
    profile = repo.profile_for_token(db, token) if token else None
    if profile is None:
        raise HTTPException(status.HTTP_401_UNAUTHORIZED, "Sesión no válida o vencida: inicia sesión de nuevo",
                            headers={"WWW-Authenticate": "Bearer"})
    return profile


@router.post("/auth/register", status_code=201)
def register(body: RegisterBody, db: Session = Depends(get_db)) -> dict:
    if not body.consent:
        raise HTTPException(422, "Se necesita el consentimiento para guardar tus datos y sesiones")
    if repo.get_profile_by_username(db, body.username) is not None:
        raise HTTPException(409, "Ese nombre de usuario ya existe")
    p = repo.create_athlete(db, body.username, body.password, body.display_name, sex=body.sex,
                            birth_year=body.birth_year, body_weight_kg=body.body_weight_kg,
                            weight_class=body.weight_class)
    return {"token": repo.issue_token(db, p.user_id), "athlete": profile_dict(p, db)}


@router.post("/auth/login")
def login(body: LoginBody, request: Request, db: Session = Depends(get_db)) -> dict:
    key = (body.username.strip().lower(), request.client.host if request.client else "")
    _check_lock(key)
    p = repo.authenticate(db, key[0], body.password)
    if p is None:
        _register_fail(key)
        raise HTTPException(status.HTTP_401_UNAUTHORIZED, "Usuario o contraseña incorrectos")
    with _fails_lock:
        _fails.pop(key, None)
    return {"token": repo.issue_token(db, p.user_id), "athlete": profile_dict(p, db)}


@router.post("/auth/logout", status_code=204)
def logout(authorization: str | None = Header(default=None), db: Session = Depends(get_db)) -> None:
    token = _bearer(authorization)
    if token:
        repo.revoke_token(db, token)


@router.get("/me")
def me(p: AthleteProfile = Depends(current_athlete), db: Session = Depends(get_db)) -> dict:
    return profile_dict(p, db)


@router.put("/me")
def update_me(body: UpdateBody, p: AthleteProfile = Depends(current_athlete),
              db: Session = Depends(get_db)) -> dict:
    changes = body.model_dump(exclude_unset=True)
    current = changes.pop("current_password", None)
    if "password" in changes:
        if not current or not repo.authenticate(db, p.username, current):
            raise HTTPException(status.HTTP_403_FORBIDDEN, "La contraseña actual no es correcta")
    p = repo.update_profile(db, p, **changes)
    out = profile_dict(p, db)
    if "password" in changes:  # los tokens anteriores quedan anulados
        out["token"] = repo.issue_token(db, p.user_id)
    return out


def _summary(s) -> dict:
    return {
        "id": s.id, "exercise": s.exercise, "started_at": s.started_at, "ended_at": s.ended_at,
        "frames": s.frames, "pose_backend": s.pose_backend, "model": s.model_name,
        "repetitions": (s.summary or {}).get("repetitions"),
    }


@router.get("/me/sessions")
def my_sessions(limit: int = 50, p: AthleteProfile = Depends(current_athlete),
                db: Session = Depends(get_db)) -> list[dict]:
    return [_summary(s) for s in repo.list_sessions(db, min(max(limit, 1), 500), user_id=p.user_id)]


@router.get("/me/sessions/{session_id}")
def my_session_detail(session_id: str, p: AthleteProfile = Depends(current_athlete),
                      db: Session = Depends(get_db)) -> dict:
    s = repo.get_session(db, session_id)
    if s is None or s.user_id != p.user_id:
        raise HTTPException(404, "Sesión no encontrada")
    return {
        "id": s.id, "exercise": s.exercise, "started_at": s.started_at, "ended_at": s.ended_at,
        "frames": s.frames, "mean_inference_ms": s.mean_inference_ms, "summary": s.summary,
        "repetitions": [
            {"id": r.id, "index": r.index, "features": r.features, "rules": r.rules,
             "reference_label": r.reference_label}
            for r in s.repetitions
        ],
    }

