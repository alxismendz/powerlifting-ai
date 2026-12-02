"""Peso muerto: variables cinemáticas por fotograma (vista lateral recomendada)."""
from __future__ import annotations

from core.biomechanics.kinematics import (
    ReferenceLength,
    SideSelector,
    inclination_from_vertical,
    joint_angle,
    segment_length,
)
from core.evaluation.extractors import MetricsExtractor


class DeadliftMetrics(MetricsExtractor):
    required_joints = ("shoulder", "hip", "knee", "ankle", "wrist")

    def __init__(self) -> None:
        self._side = SideSelector(("shoulder", "hip", "knee", "ankle"))
        self._ref = ReferenceLength()

    def compute(self, points: dict, t: float) -> dict[str, float | None]:
        side = self._side.update(points)
        if side is None:
            return {}
        s, h, k, a, w = (f"{side}_{j}" for j in self.required_joints)
        # Longitud de referencia estable del tronco (E3).
        trunk = self._ref.update(f"{side}_trunk", segment_length(points, h, s))
        # Sentido hacia donde mira el deportista (punta del pie respecto al talón).
        facing = None
        heel, toe = f"{side}_heel", f"{side}_foot_index"
        if heel in points and toe in points and points[toe].x != points[heel].x:
            facing = 1.0 if points[toe].x > points[heel].x else -1.0
        shoulder_ahead = None
        if facing is not None and trunk and w in points:
            # > 0: el hombro está por delante de la muñeca (aprox. barra).
            shoulder_ahead = (points[s].x - points[w].x) * facing / trunk
        return {
            "hip_angle": joint_angle(points, s, h, k),
            "knee_angle": joint_angle(points, h, k, a),
            "trunk_inclination": inclination_from_vertical(points, h, s),
            "shoulder_ahead_of_bar": shoulder_ahead,
            "wrist_y_norm": (points[w].y / trunk) if trunk and w in points else None,
        }
