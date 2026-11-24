"""Sentadilla: variables cinemáticas por fotograma (vista lateral recomendada)."""
from __future__ import annotations

from core.biomechanics.kinematics import (
    best_side,
    inclination_from_vertical,
    joint_angle,
    normalized_vertical_offset,
    segment_length,
)
from core.evaluation.extractors import MetricsExtractor


class SquatMetrics(MetricsExtractor):
    required_joints = ("shoulder", "hip", "knee", "ankle")

    def compute(self, points: dict, t: float) -> dict[str, float | None]:
        side = best_side(points, self.required_joints)
        if side is None:
            return {}
        s, h, k, a = (f"{side}_{j}" for j in self.required_joints)
        thigh = segment_length(points, h, k)
        return {
            "knee_angle": joint_angle(points, h, k, a),
            "hip_angle": joint_angle(points, s, h, k),
            "trunk_inclination": inclination_from_vertical(points, h, s),
            # > 0: el centro de la cadera está por debajo del de la rodilla.
            "depth_offset": normalized_vertical_offset(points, h, k, h, k),
            # Altura del hombro (aprox. barra) normalizada por el muslo, y hacia abajo.
            "shoulder_y_norm": (points[s].y / thigh) if thigh else None,
        }
