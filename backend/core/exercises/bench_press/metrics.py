"""Press de banca: variables cinemáticas por fotograma.

La vista de cámara se definirá con pruebas piloto: la simetría exige ver
ambos brazos, mientras que el ángulo del codo se aprecia mejor de lado. Se
calculan ambos lados cuando están disponibles.
"""
from __future__ import annotations

from core.biomechanics.kinematics import (
    Differentiator,
    ReferenceLength,
    SideSelector,
    joint_angle,
    segment_length,
    symmetry_index,
)
from core.evaluation.extractors import MetricsExtractor


class BenchPressMetrics(MetricsExtractor):
    required_joints = ("shoulder", "elbow", "wrist")

    def __init__(self) -> None:
        self._wrist_vy = Differentiator()
        self._ref = ReferenceLength()
        self._side = SideSelector(self.required_joints)

    def compute(self, points: dict, t: float) -> dict[str, float | None]:
        left = joint_angle(points, "left_shoulder", "left_elbow", "left_wrist")
        right = joint_angle(points, "right_shoulder", "right_elbow", "right_wrist")
        angles = [a for a in (left, right) if a is not None]
        # Lado para las variables de un solo brazo, con histéresis (E4).
        side = self._side.update(points) or "right"
        # Longitud de referencia estable del antebrazo (E3): en el press el
        # antebrazo cambia de longitud aparente al inclinarse fuera del plano.
        forearm = self._ref.update(f"{side}_forearm", segment_length(points, f"{side}_elbow", f"{side}_wrist"))
        wrist_y = (points[f"{side}_wrist"].y / forearm) if forearm and f"{side}_wrist" in points else None
        elbow_below = None
        if forearm and f"{side}_elbow" in points and f"{side}_shoulder" in points:
            elbow_below = (points[f"{side}_elbow"].y - points[f"{side}_shoulder"].y) / forearm
        return {
            "elbow_angle_left": left,
            "elbow_angle_right": right,
            "elbow_angle": sum(angles) / len(angles) if angles else None,
            "elbow_symmetry_index": symmetry_index(left, right),
            # > 0: el codo está por debajo del hombro en la imagen.
            "elbow_below_shoulder": elbow_below,
            # Velocidad vertical de la muñeca (aprox. barra), antebrazos/s.
            "wrist_vy": self._wrist_vy(wrist_y, t),
        }
