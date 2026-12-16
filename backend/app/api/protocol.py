"""Protocolo de streaming teléfono <-> servidor (versión 1).

Mensajes de texto (JSON) para control y resultados; mensajes binarios para
los fotogramas. Formato de un mensaje binario de fotograma::

    [ 4 bytes: longitud N del encabezado, entero sin signo big-endian ]
    [ N bytes: encabezado JSON UTF-8 ]
    [ resto:   imagen JPEG ]

Encabezado: {"seq": int, "ts": int (ms, reloj del teléfono), "rotation": 0|90|180|270,
"conv_ms"?: float, "rtt_ms"?: float, "lost"?: int, "stale"?: int}
(los cuatro últimos son opcionales: diagnóstico)

La especificación completa está en docs/03_protocolo_comunicacion.md.
"""
from __future__ import annotations

import json
import struct
from typing import Literal

from pydantic import BaseModel, Field

PROTOCOL_VERSION = 1
_MAX_HEADER = 4096


class ProtocolError(ValueError):
    pass


class FrameHeader(BaseModel):
    seq: int = Field(ge=0)
    ts: int = Field(ge=0, description="Marca de tiempo de captura en ms")
    rotation: Literal[0, 90, 180, 270] = 0
    # Opcionales (diagnóstico): ms que tardó el teléfono en convertir a JPEG y
    # latencia ida y vuelta del fotograma anterior medida en el teléfono.
    conv_ms: float | None = Field(default=None, ge=0)
    rtt_ms: float | None = Field(default=None, ge=0)
    # Contadores acumulados en el teléfono (opcionales, diagnóstico): fotogramas
    # sin respuesta a tiempo y fotogramas convertidos descartados sin enviar.
    lost: int | None = Field(default=None, ge=0)
    stale: int | None = Field(default=None, ge=0)


class ClientInfo(BaseModel):
    device_id: str = "desconocido"
    platform: str = "android"
    model: str | None = None
    app_version: str | None = None


class StartMessage(BaseModel):
    type: Literal["start"]
    exercise: Literal["squat", "bench_press", "deadlift"]
    protocol: int = PROTOCOL_VERSION
    camera: Literal["front", "back"] = "back"
    # Vista de cámara respecto al deportista: "lateral" (de perfil) o
    # "frontal" (de frente). Sin valor = la vista predeterminada del ejercicio
    # (clientes anteriores al 2026-12-16).
    view: Literal["lateral", "frontal"] | None = None
    record: bool = False
    client: ClientInfo = Field(default_factory=ClientInfo)


def pack_frame(header: dict, jpeg: bytes) -> bytes:
    h = json.dumps(header, separators=(",", ":")).encode("utf-8")
    return struct.pack(">I", len(h)) + h + jpeg


def unpack_frame(data: bytes) -> tuple[FrameHeader, bytes]:
    if len(data) < 4:
        raise ProtocolError("Mensaje binario demasiado corto")
    (n,) = struct.unpack(">I", data[:4])
    if n == 0 or n > _MAX_HEADER or len(data) < 4 + n:
        raise ProtocolError("Longitud de encabezado inválida")
    try:
        header = FrameHeader.model_validate_json(data[4:4 + n])
    except Exception as exc:  # noqa: BLE001
        raise ProtocolError(f"Encabezado inválido: {exc}") from exc
    jpeg = data[4 + n:]
    if not jpeg:
        raise ProtocolError("Fotograma sin imagen")
    return header, jpeg
