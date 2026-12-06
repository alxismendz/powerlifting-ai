"""Descubrimiento del servidor en la red local (UDP).

El teléfono envía en broadcast ``POWERLIFTING_AI_DISCOVER`` al puerto
``DISCOVERY_PORT``; la laptop responde con su puerto HTTP. Así el usuario no
tiene que escribir la IP (aunque siempre puede hacerlo manualmente).
"""
from __future__ import annotations

import asyncio
import json
import logging
import socket

from app.core.config import Settings

log = logging.getLogger("discovery")
MAGIC = b"POWERLIFTING_AI_DISCOVER"


class _Responder(asyncio.DatagramProtocol):
    def __init__(self, settings: Settings) -> None:
        self.settings = settings
        self.transport: asyncio.DatagramTransport | None = None

    def connection_made(self, transport) -> None:  # type: ignore[override]
        self.transport = transport

    def datagram_received(self, data: bytes, addr) -> None:  # type: ignore[override]
        if data.strip() != MAGIC or self.transport is None:
            return
        reply = {
            "service": "powerlifting_ai",
            "name": socket.gethostname(),
            "port": self.settings.port,
            "version": self.settings.app_version,
            "auth_required": bool(self.settings.api_token) or self.settings.auth_mode == "users",
        }
        self.transport.sendto(json.dumps(reply).encode("utf-8"), addr)
        log.info("Respuesta de descubrimiento enviada a %s", addr[0])


async def start_discovery(settings: Settings) -> asyncio.DatagramTransport | None:
    loop = asyncio.get_running_loop()
    try:
        transport, _ = await loop.create_datagram_endpoint(
            lambda: _Responder(settings), local_addr=("0.0.0.0", settings.discovery_port),
            allow_broadcast=True,
        )
        log.info("Descubrimiento UDP activo en el puerto %d", settings.discovery_port)
        return transport
    except OSError as exc:
        log.warning("No se pudo iniciar el descubrimiento UDP: %s", exc)
        return None
