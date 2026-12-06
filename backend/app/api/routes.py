"""Endpoints HTTP (documentación automática en /docs)."""
from __future__ import annotations

import socket
import time
from typing import Any

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel
from sqlalchemy.orm import Session

from app.api.protocol import PROTOCOL_VERSION
from app.core.config import get_settings
from app.core.network import local_ipv4_addresses
from app.core.security import Viewer, session_viewer
from app.database import repositories as repo
from app.database.session import get_db
from core.exercises.registry import describe_all
from core.pose.factory import model_status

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
    return [
        {
            "id": s.id, "exercise": s.exercise, "started_at": s.started_at, "ended_at": s.ended_at,
            "frames": s.frames, "pose_backend": s.pose_backend, "model": s.model_name,
            "repetitions": (s.summary or {}).get("repetitions"),
        }
        for s in repo.list_sessions(db, limit, user_id=viewer.user_id)
    ]


@router.get("/sessions/{session_id}", tags=["sesiones"])
def session_detail(session_id: str, viewer: Viewer = Depends(session_viewer), db: Session = Depends(get_db)) -> dict:
    s = repo.get_session(db, session_id)
    if s is None or (viewer.user_id is not None and s.user_id != viewer.user_id):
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
