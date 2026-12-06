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
        self._shank = ReferenceLength()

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
        # Rodillas adelantadas: > 0 si la rodilla está por delante de la punta
        # del pie, en longitudes de pierna (rodilla-tobillo).
        knee_forward = None
        shank = self._shank.update(f"{side}_shank", segment_length(points, k, a))
        if facing is not None and shank and toe in points:
            knee_forward = (points[k].x - points[toe].x) * facing / shank
        # Espalda redondeada (aproximación 2D sin puntos de la columna):
        # ángulo cadera-hombro-oreja (180° = alineados) y desviación del hombro
        # hacia la espalda respecto a la recta cadera-oreja, en longitudes de
        # tronco (> 0 = hombro desplazado hacia atrás/arriba, espalda curvada).
        ear = f"{side}_ear" if f"{side}_ear" in points else (
            f"{'right' if side == 'left' else 'left'}_ear")
        back_angle = joint_angle(points, h, s, ear) if ear in points else None
        back_deviation = None
        if ear in points and facing is not None and trunk:
            lx, ly = points[ear].x - points[h].x, points[ear].y - points[h].y
            sx, sy = points[s].x - points[h].x, points[s].y - points[h].y
            norm = (lx * lx + ly * ly) ** 0.5
            if norm > 0:
                back_deviation = (lx * sy - ly * sx) * (-facing) / norm / trunk
        return {
            "knee_forward": knee_forward,
            "back_angle": back_angle,
            "back_deviation": back_deviation,
            "hip_angle": joint_angle(points, s, h, k),
            "knee_angle": joint_angle(points, h, k, a),
            "trunk_inclination": inclination_from_vertical(points, h, s),
            "shoulder_ahead_of_bar": shoulder_ahead,
            "wrist_y_norm": (points[w].y / trunk) if trunk and w in points else None,
        }
