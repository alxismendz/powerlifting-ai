"""Archivos de la aplicación web (carpeta ``web/`` en la raíz del proyecto).

La app web es un cliente más, como la app Android: usa los mismos endpoints
y el mismo WebSocket. Aquí solo se sirven sus archivos estáticos con
cabeceras que evitan versiones viejas en caché (Safari guarda mucho) y
limitan lo que la página puede cargar.
"""
from __future__ import annotations

import mimetypes

from starlette.staticfiles import StaticFiles
from starlette.types import Message, Receive, Scope, Send

from app.core.config import PROJECT_ROOT

WEB_DIR = PROJECT_ROOT / "web"
mimetypes.add_type("application/manifest+json", ".webmanifest")
mimetypes.add_type("text/javascript", ".js")  # Windows a veces lo registra como text/plain

_CABECERAS = {
    b"cache-control": b"no-cache",
    b"x-content-type-options": b"nosniff",
    b"referrer-policy": b"no-referrer",
    b"x-frame-options": b"DENY",
    b"permissions-policy": b"camera=(self), microphone=(), geolocation=()",
    b"content-security-policy": (
        b"default-src 'self'; script-src 'self'; style-src 'self'; img-src 'self' data: blob:; "
        b"media-src 'self' blob:; connect-src 'self' wss:; frame-ancestors 'none'; base-uri 'none'; "
        b"form-action 'none'"
    ),
}


class ArchivosWeb(StaticFiles):
    async def __call__(self, scope: Scope, receive: Receive, send: Send) -> None:
        async def enviar(message: Message) -> None:
            if message["type"] == "http.response.start":
                previas = [(k, v) for k, v in message.get("headers", []) if k.lower() not in _CABECERAS]
                message["headers"] = previas + list(_CABECERAS.items())
            await send(message)

        await super().__call__(scope, receive, enviar)
