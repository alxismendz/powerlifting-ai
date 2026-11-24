"""Configuración de logs: consola + archivo rotativo en ``logs/backend.log``."""
from __future__ import annotations

import logging
from logging.handlers import RotatingFileHandler
from pathlib import Path


def setup_logging(level: str, log_dir: Path) -> None:
    log_dir.mkdir(parents=True, exist_ok=True)
    fmt = logging.Formatter("%(asctime)s | %(levelname)-7s | %(name)s | %(message)s")

    root = logging.getLogger()
    root.setLevel(level.upper())
    # Evita duplicar manejadores si la app se recarga (uvicorn --reload).
    for h in list(root.handlers):
        if getattr(h, "_powerlifting", False):
            root.removeHandler(h)

    console = logging.StreamHandler()
    console.setFormatter(fmt)
    console._powerlifting = True  # type: ignore[attr-defined]
    root.addHandler(console)

    file_handler = RotatingFileHandler(
        log_dir / "backend.log", maxBytes=2_000_000, backupCount=5, encoding="utf-8"
    )
    file_handler.setFormatter(fmt)
    file_handler._powerlifting = True  # type: ignore[attr-defined]
    root.addHandler(file_handler)
