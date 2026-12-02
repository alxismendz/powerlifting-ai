"""Configuración común de pruebas: motor simulado y base de datos temporal."""
from __future__ import annotations

import os
import tempfile
from pathlib import Path

_tmp = Path(tempfile.mkdtemp(prefix="plai_test_"))
os.environ.update({
    "POSE_BACKEND": "fake",
    "DATABASE_URL": f"sqlite:///{(_tmp / 'test.db').as_posix()}",
    "DISCOVERY_ENABLED": "false",
    "LOG_DIR": str(_tmp / "logs"),
    "STORAGE_ROOT": str(_tmp / "datasets"),
    "API_TOKEN": "",
    "ENVIRONMENT": "test",
})

import cv2  # noqa: E402
import numpy as np  # noqa: E402
import pytest  # noqa: E402


@pytest.fixture
def jpeg_bytes() -> bytes:
    img = np.full((480, 640, 3), 128, dtype=np.uint8)
    cv2.rectangle(img, (100, 100), (200, 300), (0, 0, 255), -1)
    ok, buf = cv2.imencode(".jpg", img, [cv2.IMWRITE_JPEG_QUALITY, 70])
    assert ok
    return buf.tobytes()


@pytest.fixture(autouse=True)
def _sin_espera_inicial(request, monkeypatch):
    """Las secuencias sintéticas empiezan a moverse en t=0. La espera inicial
    (arm_s) se prueba aparte (marca ``espera``); en el resto se desactiva."""
    if request.node.get_closest_marker("espera"):
        return
    from dataclasses import replace

    from core.exercises.base import ExerciseConfig

    original = ExerciseConfig.load.__func__

    def load(cls, path):
        return replace(original(cls, path), arm_s=0.0)

    monkeypatch.setattr(ExerciseConfig, "load", classmethod(load))
