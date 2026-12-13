"""Endpoints HTTP (documentación automática en /docs)."""
from __future__ import annotations

import socket
import time
from typing import Any

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel
from sqlalchemy.orm import Session

from app.api.cargas import carga_dict, cargas_de, cargas_para_progreso, reps_contadas
from app.api.protocol import PROTOCOL_VERSION
from app.core.config import get_settings
from app.core.network import local_ipv4_addresses
from app.core.security import Viewer, session_viewer
from app.database import repositories as repo
from app.database.session import get_db
from core.cargas import resumir_cargas
from core.exercises.registry import describe_all
from core.pose.factory import model_status
from core.progreso import analizar_progreso, umbrales_vigentes

router = APIRouter(prefix="/api/v1")
_STARTED = time.time()


@router.get("/health", tags=["sistema"])
def health() -> dict[str, Any]:
    s = get_settings()
    return {
        "status": "ok",
        "version": s.app_version,
        "protocol": PROTOCOL_VERSION,
        "pose_backend": s.pose_backend,
        "model": model_status(s.pose_config()),
        "uptime_s": round(time.time() - _STARTED, 1),
    }


@router.get("/info", tags=["sistema"])
def info() -> dict[str, Any]:
    s = get_settings()
    return {
        "name": s.app_name,
        "host": socket.gethostname(),
        "lan_ips": local_ipv4_addresses(),
        "port": s.port,
        "ws_path": "/ws/v1/stream",
        "auth_required": bool(s.api_token) or s.auth_mode == "users",
        "auth_mode": s.auth_mode,
    }


@router.get("/exercises", tags=["ejercicios"])
def exercises() -> list[dict]:
    return describe_all()


@router.get("/sessions", tags=["sesiones"])
def sessions(limit: int = 50, viewer: Viewer = Depends(session_viewer), db: Session = Depends(get_db)) -> list[dict]:
    lista = repo.list_sessions(db, limit, user_id=viewer.user_id)
    cargas = cargas_de(db, [s.id for s in lista])
    return [
        {
            "id": s.id, "exercise": s.exercise, "started_at": s.started_at, "ended_at": s.ended_at,
            "frames": s.frames, "pose_backend": s.pose_backend, "model": s.model_name,
            "repetitions": (s.summary or {}).get("repetitions"),
            "load": carga_dict(cargas.get(s.id), reps_contadas(s)),
        }
        for s in lista
    ]


@router.get("/sessions/{session_id}", tags=["sesiones"])
def session_detail(session_id: str, viewer: Viewer = Depends(session_viewer), db: Session = Depends(get_db)) -> dict:
    s = repo.get_session(db, session_id)
    if s is None or (viewer.user_id is not None and s.user_id != viewer.user_id):
        raise HTTPException(404, "Sesión no encontrada")
    return {
        "id": s.id, "exercise": s.exercise, "started_at": s.started_at, "ended_at": s.ended_at,
        "frames": s.frames, "mean_inference_ms": s.mean_inference_ms, "summary": s.summary,
        "load": carga_dict(cargas_de(db, [s.id]).get(s.id), reps_contadas(s)),
        "repetitions": [
            {"id": r.id, "index": r.index, "features": r.features, "rules": r.rules,
             "reference_label": r.reference_label}
            for r in s.repetitions
        ],
    }


class ReferenceLabel(BaseModel):
    label: dict[str, str]


@router.put("/repetitions/{rep_id}/reference", tags=["sesiones"])
def label_repetition(rep_id: int, body: ReferenceLabel, viewer: Viewer = Depends(session_viewer),
                     db: Session = Depends(get_db)) -> dict:
    """Registra el juicio del entrenador (criterio de referencia) para una repetición.

    Con cuentas activas, solo el administrador puede etiquetar."""
    if not viewer.is_admin:
        raise HTTPException(403, "Solo el administrador puede etiquetar repeticiones")
    rep = repo.set_reference_label(db, rep_id, body.label)
    if rep is None:
        raise HTTPException(404, "Repetición no encontrada")
    return {"id": rep.id, "reference_label": rep.reference_label}


@router.get("/progress/athletes", tags=["progreso"])
def progress_athletes(viewer: Viewer = Depends(session_viewer), db: Session = Depends(get_db)) -> list[dict]:
    """Deportistas que el administrador puede elegir en el informe de progreso."""
    if not viewer.is_admin:
        raise HTTPException(403, "Solo el administrador puede ver a otros deportistas")
    return repo.athletes_with_sessions(db)


@router.get("/progress", tags=["progreso"])
def progress(user_id: str | None = None, viewer: Viewer = Depends(session_viewer),
             db: Session = Depends(get_db)) -> dict:
    """Informe de progreso por ejercicio (experimental; ver ``core/progreso.py``).

    Un deportista solo ve el suyo. El administrador puede indicar ``user_id``;
    sin él ve el de su propia cuenta (o el del usuario local si no hay cuentas)."""
    if user_id is not None and not viewer.is_admin and user_id != viewer.user_id:
        raise HTTPException(403, "Solo puedes ver tu propio progreso")
    objetivo = user_id or viewer.own_user_id or viewer.user_id
    if objetivo is None:  # sin cuentas: el usuario local (solo lectura, no se crea)
        local = repo.find_local_user(db)
        objetivo = local.id if local else ""
    sesiones = [
        {"id": s.id, "exercise": s.exercise, "started_at": s.started_at,
         "repetitions": [{"rules": r.rules} for r in s.repetitions]}
        for s in repo.sessions_with_repetitions(db, objetivo)
    ]
    informe = analizar_progreso(sesiones, umbrales_vigentes())
    informe["user_id"] = objetivo
    # Complemento: peso anotado en cada sesión, para una gráfica aparte.
    informe["cargas"] = resumir_cargas(cargas_para_progreso(db, objetivo))
    return informe
