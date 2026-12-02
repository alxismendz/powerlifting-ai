"""Sentadilla: variables cinemáticas por fotograma (vista lateral recomendada)."""
from __future__ import annotations

from core.biomechanics.kinematics import (
    ReferenceLength,
    SideSelector,
    inclination_from_vertical,
    joint_angle,
    normalized_vertical_offset,
    segment_length,
)
from core.evaluation.extractors import MetricsExtractor


class SquatMetrics(MetricsExtractor):
    required_joints = ("shoulder", "hip", "knee", "ankle")

    def __init__(self) -> None:
        self._side = SideSelector(self.required_joints)
        self._ref = ReferenceLength()

    def compute(self, points: dict, t: float) -> dict[str, float | None]:
        side = self._side.update(points)
        if side is None:
            return {}
        s, h, k, a = (f"{side}_{j}" for j in self.required_joints)
        thigh_ref = self._ref.update(f"{side}_thigh", segment_length(points, h, k))
        return {
            "knee_angle": joint_angle(points, h, k, a),
            "hip_angle": joint_angle(points, s, h, k),
            "trunk_inclination": inclination_from_vertical(points, h, s),
            # > 0: el centro de la cadera está por debajo del de la rodilla.
            # Cociente adimensional (seno de la inclinación del muslo): usa la
            # longitud del mismo fotograma, que es la geométricamente correcta.
            "depth_offset": normalized_vertical_offset(points, h, k, h, k),
            # Altura del hombro (aprox. barra) en longitudes de muslo, y hacia
            # abajo. Se normaliza por una longitud de referencia estable (E3).
            "shoulder_y_norm": (points[s].y / thigh_ref) if thigh_ref else None,
        }
