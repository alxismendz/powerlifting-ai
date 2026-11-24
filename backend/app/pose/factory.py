"""Selección del motor de pose según la configuración (``POSE_BACKEND``)."""
from __future__ import annotations

from app.core.config import Settings
from app.pose.base import PoseEstimator


def create_estimator(settings: Settings) -> PoseEstimator:
    backend = settings.pose_backend
    if backend == "mediapipe":
        from app.pose.mediapipe_estimator import MediaPipePoseEstimator

        return MediaPipePoseEstimator(
            settings.mediapipe_model_path,
            settings.min_detection_confidence,
            settings.min_tracking_confidence,
        )
    if backend == "yolo":
        from app.pose.yolo_estimator import YoloPoseEstimator

        return YoloPoseEstimator(settings.yolo_model_path, settings.yolo_device)
    if backend == "fake":
        from app.pose.fake_estimator import FakePoseEstimator

        return FakePoseEstimator()
    raise ValueError(f"Motor de pose desconocido: {backend}")


def model_status(settings: Settings) -> dict:
    """Estado del modelo sin cargarlo (para /health)."""
    if settings.pose_backend == "fake":
        return {"ready": True, "detail": "Motor simulado (sin modelo real)"}
    path = (
        settings.mediapipe_model_path
        if settings.pose_backend == "mediapipe"
        else settings.yolo_model_path
    )
    if path.exists():
        return {"ready": True, "detail": str(path.name)}
    return {
        "ready": False,
        "detail": f"Falta {path.name}. Ejecute: python scripts/download_models.py",
    }
