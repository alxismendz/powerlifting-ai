"""Motor de pose basado en MediaPipe Pose Landmarker (Google, Apache-2.0).

Motivos de su elección como motor por defecto:

* Modelo preentrenado de 33 puntos (topología BlazePose), la misma que usa
  Google ML Kit en el modo local del teléfono.
* Funciona en CPU en Windows (la GPU de MediaPipe no está soportada en
  Windows), con rendimiento de tiempo real para una sola persona.
* Modo VIDEO con seguimiento entre fotogramas: reduce el parpadeo.
* Licencia Apache-2.0: compatible con un uso comercial futuro.

El archivo del modelo (``.task``) se descarga con ``scripts/download_models.py``.
"""
from __future__ import annotations

import time
from pathlib import Path

import numpy as np

from core.pose.base import Landmark, ModelInfo, PoseEstimator, PoseResult
from core.pose.skeleton import MEDIAPIPE_INDEX


class ModelNotFoundError(RuntimeError):
    pass


class MediaPipePoseEstimator(PoseEstimator):
    def __init__(
        self,
        model_path: Path,
        min_detection_confidence: float = 0.5,
        min_tracking_confidence: float = 0.5,
    ) -> None:
        if not model_path.exists():
            raise ModelNotFoundError(
                f"No se encontró el modelo {model_path}. Ejecute: python scripts/download_models.py"
            )
        import mediapipe as mp
        from mediapipe.tasks import python as mp_python
        from mediapipe.tasks.python import vision

        self._mp = mp
        options = vision.PoseLandmarkerOptions(
            base_options=mp_python.BaseOptions(
                model_asset_path=str(model_path),
                delegate=mp_python.BaseOptions.Delegate.CPU,
            ),
            running_mode=vision.RunningMode.VIDEO,
            num_poses=1,
            min_pose_detection_confidence=min_detection_confidence,
            min_pose_presence_confidence=min_detection_confidence,
            min_tracking_confidence=min_tracking_confidence,
        )
        self._landmarker = vision.PoseLandmarker.create_from_options(options)
        self._last_ts = -1
        self.info = ModelInfo(
            backend="mediapipe",
            name=model_path.stem,
            version=getattr(mp, "__version__", "desconocida"),
            num_keypoints=33,
            device="cpu",
            license="Apache-2.0",
        )

    def estimate(self, rgb_image: np.ndarray, timestamp_ms: int) -> PoseResult:
        # MediaPipe exige marcas de tiempo estrictamente crecientes.
        ts = max(int(timestamp_ms), self._last_ts + 1)
        self._last_ts = ts
        h, w = rgb_image.shape[:2]
        mp_image = self._mp.Image(
            image_format=self._mp.ImageFormat.SRGB, data=np.ascontiguousarray(rgb_image)
        )
        t0 = time.perf_counter()
        result = self._landmarker.detect_for_video(mp_image, ts)
        dt = (time.perf_counter() - t0) * 1000
        if not result.pose_landmarks:
            return PoseResult(False, w, h, {}, dt)
        raw = result.pose_landmarks[0]
        landmarks = {
            name: Landmark(
                x=float(raw[i].x),
                y=float(raw[i].y),
                confidence=float(raw[i].visibility if raw[i].visibility is not None else 0.0),
                z=float(raw[i].z),
            )
            for name, i in MEDIAPIPE_INDEX.items()
        }
        return PoseResult(True, w, h, landmarks, dt)

    def close(self) -> None:
        self._landmarker.close()
