"""Sentadilla: variables cinemáticas por fotograma en vista frontal.

De frente no se ve el ángulo de flexión de la rodilla (el muslo apunta a la
cámara), así que el contador usa la altura de la cadera sobre los tobillos,
medida en longitudes de pierna (rodilla-tobillo). Se miden además la
alineación de cada rodilla en el plano frontal (rodilla hacia dentro o
hacia fuera), la separación entre rodillas y la inclinación lateral de
hombros y cadera. Todo es 2D y necesita la cámara nivelada, a la altura de la
cadera y centrada delante del deportista.
"""
from __future__ import annotations

from core.biomechanics.frontal import (
    knee_valgus,
    knee_width_ratio,
    mean_length,
    mean_vertical_gap,
    mean_y,
    midpoint_x,
    tilt_from_horizontal,
    worst,
)
from core.biomechanics.kinematics import ReferenceLength, joint_angle, segment_length
from core.evaluation.extractors import MetricsExtractor


class FrontalLowerBodyMetrics(MetricsExtractor):
    """Variables frontales comunes a sentadilla y peso muerto."""

    required_joints = ("shoulder", "hip", "knee", "ankle")

    def __init__(self) -> None:
        # Longitudes de referencia estables (E3): pierna (rodilla-tobillo, casi
        # vertical de frente en ambos ejercicios) y ancho de cadera.
        self._shank = ReferenceLength()
        self._hip_width = ReferenceLength()

    def _both_legs(self, points: dict) -> bool:
        return all(f"{s}_{j}" in points for s in ("left", "right") for j in ("hip", "knee", "ankle"))

    def compute(self, points: dict, t: float) -> dict[str, float | None]:
        if not self._both_legs(points):
            return {}
        shank = self._shank.update("shank", mean_length(points, "knee", "ankle"))
        hip_w = self._hip_width.update("hip_width", segment_length(points, "left_hip", "right_hip"))
        mid = midpoint_x(points, "left_hip", "right_hip")
        gap = mean_vertical_gap(points, "hip", "ankle")
        hip_y, knee_y, sh_y = mean_y(points, "hip"), mean_y(points, "knee"), mean_y(points, "shoulder")
        ankle_mid = midpoint_x(points, "left_ankle", "right_ankle")
        valgus_l = knee_valgus(points, "left", mid)
        valgus_r = knee_valgus(points, "right", mid)
        return {
            # Altura de la cadera sobre los tobillos en longitudes de pierna
            # (de pie ~2; baja al flexionar). Señal del contador en esta vista.
            "hip_height": (gap / shank) if gap is not None and shank else None,
            # Ángulo cadera-rodilla-tobillo de cada pierna visto de frente
            # (180° = alineados). Se dibuja sobre cada rodilla.
            "knee_frontal_angle_left": joint_angle(points, "left_hip", "left_knee", "left_ankle"),
            "knee_frontal_angle_right": joint_angle(points, "right_hip", "right_knee", "right_ankle"),
            # Rodilla hacia dentro (+) o hacia fuera (-), la peor de las dos.
            "knee_valgus": worst(valgus_l, valgus_r),
            "knee_valgus_left": valgus_l,
            "knee_valgus_right": valgus_r,
            "knee_width_ratio": knee_width_ratio(points),
            "shoulder_tilt": tilt_from_horizontal(points, "left_shoulder", "right_shoulder"),
            "hip_tilt": tilt_from_horizontal(points, "left_hip", "right_hip"),
            # Desplazamiento lateral del centro de la cadera respecto al centro
            # de los pies, en anchos de cadera (valor absoluto).
            "hip_shift": (abs(mid - ankle_mid) / hip_w) if mid is not None and ankle_mid is not None and hip_w
            else None,
            # > 0: centro de la cadera por debajo del de la rodilla (longitudes de
            # pierna). Aproximación: de frente el muslo se acorta en la imagen.
            "depth_offset": ((hip_y - knee_y) / shank) if hip_y is not None and knee_y is not None and shank
            else None,
            # Altura de los hombros (aprox. barra) para detectar rebotes.
            "shoulder_y_norm": (sh_y / shank) if sh_y is not None and shank else None,
        }


class SquatFrontalMetrics(FrontalLowerBodyMetrics):
    pass
