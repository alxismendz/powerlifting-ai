"""Registro de pesos de entrenamiento (complemento, fuera del alcance de la tesis).

Cada deportista anota las cargas con las que entrena y ve su progreso. Un
deportista solo ve y borra lo suyo; el administrador puede consultar el de
cualquiera con ``user_id``. Sin cuentas (``AUTH_MODE=off``) todo se guarda en
el usuario local. Los rangos de validación solo descartan errores de escritura.
"""
from __future__ import annotations

from datetime import date, timedelta
from typing import Literal

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field, field_validator
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.core.security import Viewer, session_viewer
from app.database import repositories as repo
from app.database.models import TrainingLoad
from app.database.session import get_db
from core.cargas import resumir_cargas, rm_estimado

router = APIRouter(prefix="/api/v1/loads", tags=["registro de pesos"])

Ejercicio = Literal["squat", "bench_press", "deadlift"]


class CargaIn(BaseModel):
    exercise: Ejercicio
    weight_kg: float = Field(gt=0, le=600)
    sets: int = Field(default=1, ge=1, le=20)
    reps: int = Field(ge=1, le=50)
    rpe: float | None = Field(default=None, ge=1, le=10)
    trained_on: date
    notes: str | None = Field(default=None, max_length=200)

    @field_validator("trained_on")
    @classmethod
    def _no_futuro(cls, v: date) -> date:
        # Un día de margen por la diferencia de zona horaria entre teléfono y servidor.
        if v > date.today() + timedelta(days=1):
            raise ValueError("La fecha no puede ser futura")
        return v

    @field_validator("notes")
    @classmethod
    def _limpiar(cls, v: str | None) -> str | None:
        v = (v or "").strip()
        return v or None


def _dict(c: TrainingLoad) -> dict:
    return {
        "id": c.id, "exercise": c.exercise, "weight_kg": c.weight_kg, "sets": c.sets, "reps": c.reps,
        "rpe": c.rpe, "trained_on": c.trained_on.isoformat(), "notes": c.notes,
        "rm_estimado": rm_estimado(c.weight_kg, c.reps),
    }


def _propietario(viewer: Viewer, db: Session, user_id: str | None, crear: bool = False) -> str:
    """Usuario cuyos datos se consultan. Igual que en ``/progress``."""
    if user_id is not None and not viewer.is_admin and user_id != viewer.user_id:
        raise HTTPException(403, "Solo puedes ver tu propio registro")
    objetivo = user_id or viewer.own_user_id or viewer.user_id
    if objetivo is None:  # sin cuentas: usuario local
        local = repo.get_or_create_local_user(db) if crear else repo.find_local_user(db)
        objetivo = local.id if local else ""
    return objetivo


def _consulta(db: Session, uid: str, exercise: str | None):
    q = select(TrainingLoad).where(TrainingLoad.user_id == uid)
    if exercise:
        q = q.where(TrainingLoad.exercise == exercise)
    return db.scalars(q.order_by(TrainingLoad.trained_on.desc(), TrainingLoad.id.desc()))


@router.post("", status_code=201)
def registrar(body: CargaIn, viewer: Viewer = Depends(session_viewer), db: Session = Depends(get_db)) -> dict:
    """Anota una carga en la cuenta de quien la envía."""
    uid = _propietario(viewer, db, None, crear=True)
    c = TrainingLoad(user_id=uid, **body.model_dump())
    db.add(c)
    db.commit()
    return _dict(c)


@router.get("")
def listar(exercise: Ejercicio | None = None, user_id: str | None = None, limit: int = 200,
           viewer: Viewer = Depends(session_viewer), db: Session = Depends(get_db)) -> list[dict]:
    uid = _propietario(viewer, db, user_id)
    return [_dict(c) for c in list(_consulta(db, uid, exercise))[:max(1, min(limit, 1000))]]


@router.get("/summary")
def resumen(user_id: str | None = None, viewer: Viewer = Depends(session_viewer),
            db: Session = Depends(get_db)) -> dict:
    """Carga máxima, volumen y 1RM estimado por día y ejercicio."""
    uid = _propietario(viewer, db, user_id)
    registros = [{"exercise": c.exercise, "weight_kg": c.weight_kg, "sets": c.sets, "reps": c.reps,
                  "trained_on": c.trained_on} for c in _consulta(db, uid, None)]
    out = resumir_cargas(registros)
    out["user_id"] = uid
    return out


@router.delete("/{load_id}")
def borrar(load_id: int, viewer: Viewer = Depends(session_viewer), db: Session = Depends(get_db)) -> dict:
    """El deportista borra sus propias anotaciones; el administrador, cualquiera."""
    c = db.get(TrainingLoad, load_id)
    propio = c is not None and (viewer.is_admin or c.user_id == viewer.user_id)
    if not propio:
        raise HTTPException(404, "Registro no encontrado")
    db.delete(c)
    db.commit()
    return {"detail": "Registro eliminado"}
