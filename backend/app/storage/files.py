"""Almacenamiento de archivos desacoplado.

``LocalFileStorage`` guarda en disco (carpeta ``datasets/``). Para la nube se
implementa la misma interfaz con S3, Google Cloud Storage o Azure Blob, sin
cambiar a quien la usa (p. ej., el grabador de sesiones).
"""
from __future__ import annotations

import json
from abc import ABC, abstractmethod
from pathlib import Path
from typing import Any


class FileStorage(ABC):
    @abstractmethod
    def write_bytes(self, key: str, data: bytes) -> str: ...

    @abstractmethod
    def append_line(self, key: str, line: str) -> str: ...


class LocalFileStorage(FileStorage):
    def __init__(self, root: Path) -> None:
        self.root = root

    def _path(self, key: str) -> Path:
        p = (self.root / key).resolve()
        if self.root.resolve() not in p.parents:
            raise ValueError("Ruta fuera del almacenamiento")
        p.parent.mkdir(parents=True, exist_ok=True)
        return p

    def write_bytes(self, key: str, data: bytes) -> str:
        p = self._path(key)
        p.write_bytes(data)
        return key

    def append_line(self, key: str, line: str) -> str:
        with self._path(key).open("a", encoding="utf-8") as f:
            f.write(line.rstrip("\n") + "\n")
        return key


class SessionRecorder:
    """Graba landmarks (y opcionalmente fotogramas) de una sesión para
    construir datasets propios. Solo debe activarse con consentimiento
    informado del participante."""

    def __init__(self, storage: FileStorage, session_id: str, save_frames: bool) -> None:
        self.storage = storage
        self.base = f"raw/{session_id}"
        self.save_frames = save_frames

    @property
    def landmarks_key(self) -> str:
        return f"{self.base}/landmarks.jsonl"

    def record(self, seq: int, t: float, payload: dict[str, Any], jpeg: bytes | None) -> None:
        self.storage.append_line(self.landmarks_key, json.dumps({"seq": seq, "t": t, **payload}))
        if self.save_frames and jpeg is not None:
            self.storage.write_bytes(f"{self.base}/frames/{seq:06d}.jpg", jpeg)
