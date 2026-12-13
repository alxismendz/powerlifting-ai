"""Punto de entrada del backend Powerlifting AI.

Ejecutar desde la carpeta ``backend``::

    python -m app.main            (o)    uvicorn app.main:app --host 0.0.0.0 --port 8000
"""
from __future__ import annotations

import logging
from contextlib import asynccontextmanager

from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import RedirectResponse

from app.api import auth, cargas, routes, ws_stream
from app.api.web import WEB_DIR, ArchivosWeb
from app.core.config import get_settings
from app.core.logging_config import setup_logging
from app.core.network import local_ipv4_addresses
from app.database.session import init_engine
from app.services.discovery import start_discovery
from core.pose.factory import model_status

log = logging.getLogger("app")


@asynccontextmanager
async def lifespan(app: FastAPI):
    s = get_settings()
    setup_logging(s.log_level, s.log_dir)
    init_engine(s.database_url)
    transport = await start_discovery(s) if s.discovery_enabled else None
    status = model_status(s.pose_config())
    log.info("Motor de pose: %s | modelo: %s", s.pose_backend, status["detail"])
    if not status["ready"]:
        log.warning("El modelo no está disponible: %s", status["detail"])
    ips = local_ipv4_addresses() or ["(no se detectó IP de red local)"]
    log.info("Servidor listo. Escriba en el teléfono una de estas direcciones:")
    for ip in ips:
        log.info("    %s:%d", ip, s.port)
    yield
    if transport is not None:
        transport.close()


def create_app() -> FastAPI:
    s = get_settings()
    app = FastAPI(
        title=s.app_name,
        version=s.app_version,
        description="API local de evaluación técnica de powerlifting por visión artificial.",
        lifespan=lifespan,
    )
    app.add_middleware(
        CORSMiddleware, allow_origins=s.cors_origins, allow_methods=["*"], allow_headers=["*"]
    )
    app.include_router(routes.router)
    app.include_router(auth.router)
    app.include_router(auth.admin_router)
    app.include_router(cargas.router)
    app.include_router(ws_stream.router)
    # Aplicación web (iPhone y cualquier navegador): mismos endpoints y mismo
    # WebSocket que la app Android. Solo se sirve si existe la carpeta web/.
    if s.web_enabled and WEB_DIR.is_dir():
        app.mount("/web", ArchivosWeb(directory=WEB_DIR, html=True), name="web")

        @app.get("/", include_in_schema=False)
        def inicio() -> RedirectResponse:
            return RedirectResponse("/web/")
    return app


app = create_app()


if __name__ == "__main__":
    import uvicorn

    settings = get_settings()
    uvicorn.run("app.main:app", host=settings.host, port=settings.port, log_level="info")
