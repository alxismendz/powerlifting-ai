"""Módulo 2: press de banca.

La vista de cámara se definirá en el Capítulo III: la simetría exige ver
ambos brazos, mientras que la profundidad del codo se aprecia mejor de lado.
El analizador calcula ambos lados cuando están disponibles.
"""
from __future__ import annotations

from app.biomechanics.kinematics import (
    Differentiator,
    joint_angle,
    normalized_vertical_offset,
    segment_length,
    symmetry_index,
)
from app.biomechanics.phases import Repetition
from app.exercises.base import ExerciseAnalyzer, ExerciseConfig


class BenchPressAnalyzer(ExerciseAnalyzer):
    required_joints = ("shoulder", "elbow", "wrist")

    def __init__(self, config: ExerciseConfig) -> None:
        super().__init__(config)
        self._wrist_vy = Differentiator()

    def compute_metrics(self, points: dict, t: float) -> dict[str, float | None]:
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

    def rep_features(self, rep: Repetition) -> dict[str, float | None]:
        last = rep.samples[-1] if rep.samples else {}
        pause = None
        vmax = self.config.params.get("pause_max_wrist_speed")
        if vmax is not None:
            # Duración del tramo continuo más largo con la muñeca casi inmóvil.
            pause, run_start = 0.0, None
            for s in rep.samples:
                v = s.get("wrist_vy")
                if v is not None and abs(v) <= vmax:
                    run_start = s["t"] if run_start is None else run_start
                    pause = max(pause, s["t"] - run_start)
                else:
                    run_start = None
        return {
            "min_elbow_angle": self.extreme(rep, "elbow_angle", min),
            "elbow_angle_end": last.get("elbow_angle"),
            "max_elbow_below_shoulder": self.extreme(rep, "elbow_below_shoulder", max),
            "max_symmetry_index": self.extreme(rep, "elbow_symmetry_index", max),
            "pause_duration_s": pause,
        }
