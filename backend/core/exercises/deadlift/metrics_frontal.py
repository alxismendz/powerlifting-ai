"""Peso muerto: variables cinemáticas por fotograma en vista frontal.

Mismas variables que la sentadilla frontal (altura de la cadera como señal del
contador, rodillas, inclinación de hombros y cadera) más la inclinación de la
barra (recta entre ambas muñecas) y su altura para detectar descensos.
"""
from __future__ import annotations

from core.biomechanics.frontal import mean_y, tilt_from_horizontal
from core.exercises.squat.metrics_frontal import FrontalLowerBodyMetrics


class DeadliftFrontalMetrics(FrontalLowerBodyMetrics):
    required_joints = ("shoulder", "hip", "knee", "ankle", "wrist")

    def compute(self, points: dict, t: float) -> dict[str, float | None]:
        out = super().compute(points, t)
        if not out:
            return out
        shank = self._shank.update("shank", None)  # solo lee la referencia actual
        wy = mean_y(points, "wrist")
        out.pop("shoulder_y_norm", None)
        out["bar_tilt"] = tilt_from_horizontal(points, "left_wrist", "right_wrist")
        out["wrist_y_norm"] = (wy / shank) if wy is not None and shank else None
        return out
