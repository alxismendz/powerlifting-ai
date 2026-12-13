"""Peso de la barra en cada sesión (complemento, fuera del alcance de la tesis).

El deportista anota, desde el historial, con cuánto peso hizo la serie de una
sesión. Solo el dueño de la sesión o el administrador pueden anotarlo o
borrarlo. Los rangos de validación solo descartan errores de escritura.
"""
from __future__ import annotations

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field, field_validator
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.core.security import Viewer, session_viewer
from app.database.models import SessionLoad, TrainingSession
from app.database.session import get_db
from core.cargas import rm_estimado

router = APIRouter(prefix="/api/v1", tags=["peso por sesión"])


class CargaIn(BaseModel):
    weight_kg: float = Field(gt=0, le=600)
    reps: int | None = Field(default=None, ge=1, le=50)  # None = las contadas en la sesión
    rpe: float | None = Field(default=None, ge=1, le=10)
    notes: str | None = Field(default=None, max_length=200)

    @field_validator("notes")
    @classmethod
    def _limpiar(cls, v: str | None) -> str | None:
        v = (v or "").strip()
        return v or None


def reps_contadas(s: TrainingSession) -> int | None:
    n = (s.summary or {}).get("repetitions")
    return n if isinstance(n, int) else None


def carga_dict(c: SessionLoad | None, contadas: int | None) -> dict | None:
    """Peso anotado de una sesión, o None si no tiene."""
    if c is None:
        return None
    reps = c.reps if c.reps is not None else contadas
    return {"weight_kg": c.weight_kg, "reps": reps, "reps_corregidas": c.reps is not None,
            "rpe": c.rpe, "notes": c.notes, "rm_estimado": rm_estimado(c.weight_kg, reps)}


def cargas_de(db: Session, session_ids: list[str]) -> dict[str, SessionLoad]:
    if not session_ids:
        return {}
    return {c.session_id: c for c in db.scalars(select(SessionLoad).where(SessionLoad.session_id.in_(session_ids)))}


def _sesion_propia(db: Session, session_id: str, viewer: Viewer) -> TrainingSession:
    s = db.get(TrainingSession, session_id)
    if s is None or (viewer.user_id is not None and s.user_id != viewer.user_id):
        raise HTTPException(404, "Sesión no encontrada")
    return s


@router.put("/sessions/{session_id}/load")
def anotar_peso(session_id: str, body: CargaIn, viewer: Viewer = Depends(session_viewer),
                db: Session = Depends(get_db)) -> dict:
    """Anota o corrige el peso con el que se hizo la serie de la sesión."""
    s = _sesion_propia(db, session_id, viewer)
    c = db.get(SessionLoad, session_id) or SessionLoad(session_id=session_id, user_id=s.user_id)
    c.weight_kg, c.reps, c.rpe, c.notes = body.weight_kg, body.reps, body.rpe, body.notes
    db.add(c)
    db.commit()
    return carga_dict(c, reps_contadas(s))


@router.delete("/sessions/{session_id}/load")
def borrar_peso(session_id: str, viewer: Viewer = Depends(session_viewer), db: Session = Depends(get_db)) -> dict:
    _sesion_propia(db, session_id, viewer)
    c = db.get(SessionLoad, session_id)
    if c is not None:
        db.delete(c)
        db.commit()
    return {"detail": "Peso eliminado"}


def cargas_para_progreso(db: Session, user_id: str) -> list[dict]:
    """Sesiones con peso de un usuario, en el formato de ``core.cargas``."""
    filas = db.execute(
        select(TrainingSession, SessionLoad).join(SessionLoad, SessionLoad.session_id == TrainingSession.id)
        .where(TrainingSession.user_id == user_id).order_by(TrainingSession.started_at))
    out = []
    for s, c in filas:
        reps = c.reps if c.reps is not None else reps_contadas(s)
        out.append({"session_id": s.id, "exercise": s.exercise, "weight_kg": c.weight_kg, "reps": reps,
                    "started_at": s.started_at})
    return out

