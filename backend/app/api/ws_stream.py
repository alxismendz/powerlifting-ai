"""Endpoint WebSocket ``/ws/v1/stream``.

Control de flujo: el teléfono envía un fotograma y espera el resultado antes
de enviar el siguiente (un fotograma "en vuelo"). Así la latencia no se
acumula aunque la laptop procese más lento de lo que captura el teléfono:
simplemente se analizan menos fotogramas por segundo.
"""
from __future__ import annotations

import asyncio
import json
import logging
import uuid

from fastapi import APIRouter, Query, WebSocket, WebSocketDisconnect
from pydantic import ValidationError

from app.api.protocol import ProtocolError, StartMessage, unpack_frame
from app.core.config import get_settings
from app.core.security import account_for_access_token, token_is_valid
from app.database import repositories as repo
from app.database.session import SessionLocal
from app.services.stream_session import StreamSession
from app.storage.files import LocalFileStorage, SessionRecorder
from core.exercises.registry import create_analyzer
from core.pose.factory import create_estimator
from core.pose.mediapipe_estimator import ModelNotFoundError
from core.vision.frame_decoder import FrameDecodeError

log = logging.getLogger("stream")
router = APIRouter()

_active = 0
# Subprotocolo que ofrece la app web; el servidor lo devuelve al aceptar.
WEB_SUBPROTOCOL = "powerlifting-ai.v1"
_lock = asyncio.Lock()


async def _send_error(ws: WebSocket, code: str, message: str) -> None:
    await ws.send_json({"type": "error", "code": code, "message": message})


def _db_call(fn, *args, **kwargs):
    with SessionLocal() as db:
        return fn(db, *args, **kwargs)


@router.websocket("/ws/v1/stream")
async def stream(ws: WebSocket, token: str | None = Query(default=None)) -> None:
    """El token puede llegar en la cabecera ``Authorization: Bearer`` (app
    actual: no queda escrito en los registros de acceso ni de proxies), en el
    subprotocolo ``auth.<token>`` (app web: un navegador no puede poner
    cabeceras en un WebSocket, pero sí subprotocolos) o en ``?token=``
    (clientes anteriores)."""
    headers = getattr(ws, "headers", None)
    auth = (headers.get("authorization") if headers is not None else None) or ""
    subprotocolo: str | None = None
    if auth.lower().startswith("bearer "):
        token = auth[7:].strip()
    else:
        ofrecidos = [p.strip() for p in ((headers.get("sec-websocket-protocol") if headers is not None
                                          else None) or "").split(",")]
        if WEB_SUBPROTOCOL in ofrecidos:
            subprotocolo = WEB_SUBPROTOCOL
            token = next((p[5:] for p in ofrecidos if p.startswith("auth.")), None)
    global _active
    settings = get_settings()
    account_user_id: str | None = None
    if settings.auth_mode == "users":
        acc = await asyncio.to_thread(_db_call, account_for_access_token, token)
        if acc is None:
            await ws.close(code=4401)
            return
        account_user_id = acc.user_id
    elif not token_is_valid(token):
        await ws.close(code=4401)
        return
    if subprotocolo is None:
        await ws.accept()
    else:
        await ws.accept(subprotocol=subprotocolo)

    async with _lock:
        if _active >= settings.max_concurrent_streams:
            await _send_error(ws, "busy", "Servidor ocupado: demasiadas sesiones activas")
            await ws.close(code=1013)
            return
        _active += 1

    session: StreamSession | None = None
    session_id = str(uuid.uuid4())
    try:
        try:
            raw = await asyncio.wait_for(ws.receive_text(), timeout=15)
            start = StartMessage.model_validate_json(raw)
        except (asyncio.TimeoutError, ValidationError, ValueError) as exc:
            await _send_error(ws, "bad_start", f"Se esperaba un mensaje 'start' válido: {exc}")
            return

        try:
            estimator = await asyncio.to_thread(create_estimator, settings.pose_config())
        except ModelNotFoundError as exc:
            await _send_error(ws, "model_missing", str(exc))
            return
        except Exception as exc:  # noqa: BLE001
            log.exception("No se pudo cargar el motor de pose")
            await _send_error(ws, "model_error", f"No se pudo cargar el modelo: {exc}")
            return

        recorder = None
        if start.record and settings.record_landmarks:
            recorder = SessionRecorder(LocalFileStorage(settings.storage_root), session_id, settings.record_frames)
        session = StreamSession(settings, estimator, create_analyzer(start.exercise), recorder)

        if account_user_id is None:
            account_user_id = (await asyncio.to_thread(_db_call, repo.get_or_create_local_user)).id
        c = start.client
        await asyncio.to_thread(_db_call, repo.upsert_device, c.device_id, c.platform, c.model, c.app_version)
        info = estimator.info
        await asyncio.to_thread(
            _db_call, repo.create_session, id=session_id, user_id=account_user_id, device_id=c.device_id,
            exercise=start.exercise, pose_backend=info.backend, model_name=info.name,
            model_version=info.version, recording_path=recorder.landmarks_key if recorder else None,
        )
        log.info("Sesión %s iniciada: %s desde %s (%s)", session_id, start.exercise, c.device_id, ws.client)
        await ws.send_json(session.ready_message(session_id))

        while True:
            msg = await ws.receive()
            if msg["type"] == "websocket.disconnect":
                break
            if msg.get("bytes") is not None:
                try:
                    header, jpeg = unpack_frame(msg["bytes"])
                    result = await asyncio.to_thread(session.process_frame, header, jpeg)
                except (ProtocolError, FrameDecodeError) as exc:
                    await _send_error(ws, "bad_frame", str(exc))
                    continue
                await ws.send_json(result)
                if "completed_rep" in result:
                    await asyncio.to_thread(_db_call, repo.add_repetition, session_id, result["completed_rep"])
            elif msg.get("text") is not None:
                try:
                    data = json.loads(msg["text"])
                except json.JSONDecodeError:
                    await _send_error(ws, "bad_json", "JSON inválido")
                    continue
                kind = data.get("type")
                if kind == "ping":
                    await ws.send_json({"type": "pong", "ts": data.get("ts")})
                elif kind == "stop":
                    for rep in session.flush_pending():
                        await asyncio.to_thread(_db_call, repo.add_repetition, session_id, rep)
                    await ws.send_json(session.summary())
                    break
                else:
                    await _send_error(ws, "unknown_type", f"Tipo de mensaje desconocido: {kind}")
    except WebSocketDisconnect:
        pass
    finally:
        try:
            if session is not None:
                for rep in session.flush_pending():  # desconexión sin "stop"
                    await asyncio.to_thread(_db_call, repo.add_repetition, session_id, rep)
                summary = session.summary()
                await asyncio.to_thread(
                    _db_call, repo.close_session, session_id, session.stats.frames,
                    session.stats.mean_inference_ms, summary,
                )
                session.close()
                log.info("Sesión %s finalizada: %d fotogramas, %d repeticiones",
                         session_id, session.stats.frames, summary["repetitions"])
        finally:
            # Siempre se libera el cupo, aunque la tarea se cancele mientras
            # guarda (antes quedaba ocupado y el servidor respondía "busy").
            # Sin await: en el bucle de eventos no hay carrera con el lock.
            _active -= 1
        try:
            await ws.close()
        except (RuntimeError, WebSocketDisconnect):
            # El cliente ya cerró (p. ej. el teléfono finalizó y se desconectó
            # antes del cierre del servidor): no hay nada más que cerrar.
            pass
