"""Motor de pose simulado.

No analiza la imagen: genera un esqueleto en vista lateral que realiza
sentadillas a ritmo constante. Sirve para:

* Probar la comunicación teléfono <-> laptop antes de descargar un modelo.
* Ejecutar las pruebas automatizadas sin depender de archivos de modelo.

Se activa con ``POSE_BACKEND=fake`` en el archivo ``.env``.
"""
from __future__ import annotations

import math

import numpy as np

from core.pose.base import Landmark, ModelInfo, PoseEstimator, PoseResult


class FakePoseEstimator(PoseEstimator):
    def __init__(self, period_s: float = 3.0) -> None:
        self.period_s = period_s
        self.info = ModelInfo(
            backend="fake", name="sentadilla_simulada", version="1", num_keypoints=21,
            device="cpu", license="N/A",
        )

    def estimate(self, rgb_image: np.ndarray, timestamp_ms: int) -> PoseResult:
        h, w = rgb_image.shape[:2]
        # Profundidad 0 (de pie) -> 1 (abajo) con forma sinusoidal.
        phase = (timestamp_ms / 1000.0) % self.period_s / self.period_s
        depth = 0.5 - 0.5 * math.cos(2 * math.pi * phase)

        # Geometría en unidades de imagen (y hacia abajo), vista lateral derecha.
        ankle = np.array([0.50, 0.90])
        shank, thigh, trunk = 0.20, 0.20, 0.25
        knee_dir = math.radians(-90 + 35 * depth)  # tibia se inclina hacia delante
        knee = ankle + shank * np.array([math.cos(knee_dir), math.sin(knee_dir)])
        hip_dir = math.radians(-90 - 95 * depth)  # muslo gira hacia atrás
        hip = knee + thigh * np.array([math.cos(hip_dir), math.sin(hip_dir)])
        trunk_dir = math.radians(-90 + 40 * depth)  # tronco se inclina hacia delante
        shoulder = hip + trunk * np.array([math.cos(trunk_dir), math.sin(trunk_dir)])
        elbow = shoulder + np.array([0.06, 0.05])
        wrist = shoulder + np.array([0.02, 0.0])
        nose = shoulder + np.array([0.03, -0.08])

        pts = {
            "nose": nose, "right_shoulder": shoulder, "right_elbow": elbow,
            "right_wrist": wrist, "right_hip": hip, "right_knee": knee,
            "right_ankle": ankle, "right_heel": ankle + [-0.03, 0.01],
            "right_foot_index": ankle + [0.07, 0.01],
        }
        landmarks: dict[str, Landmark] = {}
        for name, p in pts.items():
            landmarks[name] = Landmark(float(p[0]), float(p[1]), 0.95)
            # Lado izquierdo ocluido parcialmente (vista lateral): baja confianza.
            left = name.replace("right_", "left_")
            if left != name:
                landmarks[left] = Landmark(float(p[0]) - 0.01, float(p[1]), 0.30)
        return PoseResult(True, w, h, landmarks, 1.0)
