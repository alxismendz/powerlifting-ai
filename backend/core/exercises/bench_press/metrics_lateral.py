"""Press de banca: variables cinemáticas por fotograma en vista de perfil.

De lado solo se ve bien el brazo cercano a la cámara: el ángulo del codo,
la altura del codo y de la muñeca (aprox. barra) y la inclinación del
antebrazo se miden con ese brazo (elegido con histéresis, E4). No hay
simetría entre brazos en esta vista. Se añade la trayectoria horizontal de la
barra (muñeca), que de frente no se ve.
"""
from __future__ import annotations

from core.biomechanics.kinematics import (
    Differentiator,
    ReferenceLength,
    SideSelector,
    inclination_from_vertical,
    joint_angle,
    segment_length,
)
from core.exercises.bench_press.metrics import BenchPressMetrics


class BenchPressLateralMetrics(BenchPressMetrics):
    required_joints = ("shoulder", "elbow", "wrist")

    def __init__(self) -> None:
        super().__init__()
        self._arm = SideSelector(self.required_joints)
        self._forearm = ReferenceLength()
        self._vy = Differentiator()

    def compute(self, points: dict, t: float) -> dict[str, float | None]:
        # Medidas de pies y cadera (referencia sin veredicto): las mismas que
        # en la vista frontal; de perfil se ven mejor.
        base = super().compute(points, t)
        side = self._arm.update(points)
        out = {k: base.get(k) for k in ("foot_x_norm", "foot_y_norm", "hip_y_norm")}
        if side is None:
            return out
        s, e, w = (f"{side}_{j}" for j in self.required_joints)
        forearm = self._forearm.update(f"{side}_forearm", segment_length(points, e, w))
        wy = points[w].y / forearm if forearm else None
        out.update({
            "elbow_angle": joint_angle(points, s, e, w),
            # > 0: el codo está por debajo del hombro (hacia el suelo).
            "elbow_below_shoulder": ((points[e].y - points[s].y) / forearm) if forearm else None,
            # 0° = antebrazo vertical; se mira en el punto más bajo.
            "forearm_inclination": inclination_from_vertical(points, e, w),
            # Posición horizontal de la muñeca (barra) en longitudes de antebrazo.
            "wrist_x_norm": (points[w].x / forearm) if forearm else None,
            "wrist_vy": self._vy(wy, t),
        })
        return out
