"""Selección del motor de pose.

El núcleo no conoce la configuración de la aplicación (``.env``/FastAPI):
recibe un ``PoseConfig`` con lo estrictamente necesario. La aplicación lo
construye con ``Settings.pose_config()``; un script o un notebook (p. ej.,
en Google Colab) puede construirlo directamente.
"""
from __future__ import annotations

from dataclasses import dataclass
from pathlib import Path
from typing import Literal

from core.pose.base import PoseEstimator

PoseBackend = Literal["mediapipe", "yolo", "fake"]


@dataclass(frozen=True)
class PoseConfig:
    backend: PoseBackend = "mediapipe"
    mediapipe_model_path: Path = Path("models/pose/pose_landmarker_full.task")
    yolo_model_path: Path = Path("models/pose/yolo11n-pose.pt")
    yolo_device: str = "cuda:0"
    min_detection_confidence: float = 0.5
    min_tracking_confidence: float = 0.5

    @property
    def model_path(self) -> Path | None:
        if self.backend == "mediapipe":
            return self.mediapipe_model_path
        if self.backend == "yolo":
            return self.yolo_model_path
        return None


def create_estimator(config: PoseConfig) -> PoseEstimator:
    backend = config.backend
    if backend == "mediapipe":
        from core.pose.mediapipe_estimator import MediaPipePoseEstimator

        return MediaPipePoseEstimator(
            config.mediapipe_model_path,
            config.min_detection_confidence,
            config.min_tracking_confidence,
        )
    if backend == "yolo":
        from core.pose.yolo_estimator import YoloPoseEstimator

        return YoloPoseEstimator(config.yolo_model_path, config.yolo_device)
    if backend == "fake":
        from core.pose.fake_estimator import FakePoseEstimator

        return FakePoseEstimator()
    raise ValueError(f"Motor de pose desconocido: {backend}")


def model_status(config: PoseConfig) -> dict:
    """Estado del modelo sin cargarlo (para /health)."""
    path = config.model_path
    if path is None:
        return {"ready": True, "detail": "Motor simulado (sin modelo real)"}
    if path.exists():
        return {"ready": True, "detail": str(path.name)}
    return {
        "ready": False,
        "detail": f"Falta {path.name}. Ejecute: python scripts/download_models.py",
    }
