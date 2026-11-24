"""Press de banca: variables cinemáticas por fotograma.

La vista de cámara se definirá con pruebas piloto: la simetría exige ver
ambos brazos, mientras que el ángulo del codo se aprecia mejor de lado. Se
calculan ambos lados cuando están disponibles.
"""
from __future__ import annotations

from core.biomechanics.kinematics import (
    Differentiator,
    joint_angle,
    normalized_vertical_offset,
    segment_length,
    symmetry_index,
)
from core.evaluation.extractors import MetricsExtractor


class BenchPressMetrics(MetricsExtractor):
    required_joints = ("shoulder", "elbow", "wrist")

    def __init__(self) -> None:
        self._wrist_vy = Differentiator()

    def compute(self, points: dict, t: float) -> dict[str, float | None]:
        left = joint_angle(points, "left_shoulder", "left_elbow", "left_wrist")
        right = joint_angle(points, "right_shoulder", "right_elbow", "right_wrist")
        angles = [a for a in (left, right) if a is not None]
        side = "left" if left is not None and (right is None or
                                               points["left_elbow"].confidence >= points["right_elbow"].confidence) else "right"
        forearm = segment_length(points, f"{side}_elbow", f"{side}_wrist")
        wrist_y = (points[f"{side}_wrist"].y / forearm) if forearm and f"{side}_wrist" in points else None
        return {
            "elbow_angle_left": left,
            "elbow_angle_right": right,
            "elbow_angle": sum(angles) / len(angles) if angles else None,
            "elbow_symmetry_index": symmetry_index(left, right),
            # > 0: el codo está por debajo del hombro en la imagen.
            "elbow_below_shoulder": normalized_vertical_offset(
                points, f"{side}_elbow", f"{side}_shoulder", f"{side}_elbow", f"{side}_wrist"),
            # Velocidad vertical de la muñeca (aprox. barra), antebrazos/s.
            "wrist_vy": self._wrist_vy(wrist_y, t),
        }
