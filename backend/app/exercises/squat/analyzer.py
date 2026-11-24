"""Módulo 1: sentadilla (vista lateral recomendada)."""
from __future__ import annotations

from app.biomechanics.kinematics import (
    best_side,
    inclination_from_vertical,
    joint_angle,
    normalized_vertical_offset,
    segment_length,
)
from app.biomechanics.phases import Repetition
from app.exercises.base import ExerciseAnalyzer


class SquatAnalyzer(ExerciseAnalyzer):
    required_joints = ("shoulder", "hip", "knee", "ankle")

    def compute_metrics(self, points: dict, t: float) -> dict[str, float | None]:
        side = best_side(points, self.required_joints)
        if side is None:
            return {}
        s, h, k, a = (f"{side}_{j}" for j in self.required_joints)
        thigh = segment_length(points, h, k)
        return {
            "knee_angle": joint_angle(points, h, k, a),
            "hip_angle": joint_angle(points, s, h, k),
            "trunk_inclination": inclination_from_vertical(points, h, s),
            # > 0: la cadera está por debajo de la rodilla (criterio IPF de profundidad).
            "depth_offset": normalized_vertical_offset(points, h, k, h, k),
            # Altura del hombro (aprox. barra) normalizada por el muslo, y hacia abajo.
            "shoulder_y_norm": (points[s].y / thigh) if thigh else None,
        }

    def rep_features(self, rep: Repetition) -> dict[str, float | None]:
        first, last = rep.samples[0] if rep.samples else {}, rep.samples[-1] if rep.samples else {}
        # Mayor retroceso hacia abajo del hombro durante el ascenso (doble rebote).
        ascent = [s for s in rep.samples if s["t"] >= rep.turn_t and s.get("shoulder_y_norm") is not None]
        reversal = None
        if len(ascent) >= 2:
            best = ascent[0]["shoulder_y_norm"]  # y decrece al subir
            reversal = 0.0
            for s in ascent[1:]:
                y = s["shoulder_y_norm"]
                reversal = max(reversal, y - best)
                best = min(best, y)
        return {
            "min_knee_angle": self.extreme(rep, "knee_angle", min),
            "max_depth_offset": self.extreme(rep, "depth_offset", max),
            "max_trunk_inclination": self.extreme(rep, "trunk_inclination", max),
            "knee_angle_start": first.get("knee_angle"),
            "knee_angle_end": last.get("knee_angle"),
            "ascent_reversal": reversal,
        }
