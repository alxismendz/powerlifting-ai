"""Motor de pose opcional basado en YOLO-pose (Ultralytics, 17 puntos COCO).

Cuándo usarlo:
* Para aprovechar la GPU NVIDIA (GTX 1650, 4 GB) mediante PyTorch + CUDA.
* Si en el futuro se necesita ajustar (fine-tuning) un modelo de pose con
  datos propios: Ultralytics trae el flujo de entrenamiento listo.

Advertencia de licencia: Ultralytics se distribuye bajo AGPL-3.0. Para un
producto comercial cerrado se requiere su licencia empresarial o sustituirlo
por una alternativa permisiva (p. ej., RTMPose/MMPose, Apache-2.0).

Instalación: ``pip install -r backend/requirements-gpu.txt``.
"""
from __future__ import annotations

import time
from pathlib import Path

import numpy as np

from core.pose.base import Landmark, ModelInfo, PoseEstimator, PoseResult
from core.pose.mediapipe_estimator import ModelNotFoundError
from core.pose.skeleton import COCO_INDEX


class YoloPoseEstimator(PoseEstimator):
    def __init__(self, model_path: Path, device: str = "cuda:0") -> None:
        if not model_path.exists():
            raise ModelNotFoundError(
                f"No se encontró el modelo {model_path}. Ejecute: "
                "python scripts/download_models.py --yolo"
            )
        try:
            from ultralytics import YOLO
        except ImportError as exc:  # pragma: no cover - depende de la instalación
            raise RuntimeError(
                "Ultralytics no está instalado. Ejecute: pip install -r backend/requirements-gpu.txt"
            ) from exc
        import torch

        if device.startswith("cuda") and not torch.cuda.is_available():
            device = "cpu"
        self._model = YOLO(str(model_path))
        self._device = device
        self._half = device.startswith("cuda")
        self.info = ModelInfo(
            backend="yolo",
            name=model_path.stem,
            version=str(getattr(__import__("ultralytics"), "__version__", "desconocida")),
            num_keypoints=17,
            device=device,
            license="AGPL-3.0",
        )

    def estimate(self, rgb_image: np.ndarray, timestamp_ms: int) -> PoseResult:
        h, w = rgb_image.shape[:2]
        bgr = rgb_image[:, :, ::-1]
        t0 = time.perf_counter()
        results = self._model.predict(
            bgr, device=self._device, half=self._half, verbose=False, max_det=5
        )
        dt = (time.perf_counter() - t0) * 1000
        r = results[0]
        if r.keypoints is None or r.boxes is None or len(r.boxes) == 0:
            return PoseResult(False, w, h, {}, dt)
        # Se analiza la persona de mayor área (el deportista en primer plano).
        areas = (r.boxes.xywh[:, 2] * r.boxes.xywh[:, 3]).cpu().numpy()
        k = int(np.argmax(areas))
        xyn = r.keypoints.xyn[k].cpu().numpy()
        conf = (
            r.keypoints.conf[k].cpu().numpy()
            if r.keypoints.conf is not None
            else np.ones(len(xyn))
        )
        landmarks = {
            name: Landmark(float(xyn[i][0]), float(xyn[i][1]), float(conf[i]))
            for name, i in COCO_INDEX.items()
        }
        return PoseResult(True, w, h, landmarks, dt)
