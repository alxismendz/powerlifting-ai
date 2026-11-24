"""Módulo 3: peso muerto (vista lateral recomendada)."""
from __future__ import annotations

from app.biomechanics.kinematics import (
    best_side,
    inclination_from_vertical,
    joint_angle,
    segment_length,
)
from app.biomechanics.phases import Repetition
from app.exercises.base import ExerciseAnalyzer


class DeadliftAnalyzer(ExerciseAnalyzer):
    required_joints = ("shoulder", "hip", "knee", "ankle", "wrist")

    def compute_metrics(self, points: dict, t: float) -> dict[str, float | None]:
        side = best_side(points, ("shoulder", "hip", "knee", "ankle"))
        if side is None:
            return {}
        s, h, k, a, w = (f"{side}_{j}" for j in self.required_joints)
        trunk = segment_length(points, h, s)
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

    def rep_features(self, rep: Repetition) -> dict[str, float | None]:
        top = self.sample_at(rep, rep.turn_t)  # instante de máxima extensión de cadera
        ascent = [s for s in rep.samples if s["t"] <= rep.turn_t and s.get("wrist_y_norm") is not None]
        reversal = None
        if len(ascent) >= 2:
            best, reversal = ascent[0]["wrist_y_norm"], 0.0
            for s in ascent[1:]:
                y = s["wrist_y_norm"]
                reversal = max(reversal, y - best)  # bajada de la barra durante la subida
                best = min(best, y)
        return {
            "max_hip_angle": self.extreme(rep, "hip_angle", max),
            "knee_angle_at_lockout": top.get("knee_angle"),
            "hip_angle_at_lockout": top.get("hip_angle"),
            "shoulder_ahead_at_lockout": top.get("shoulder_ahead_of_bar"),
            "ascent_reversal": reversal,
        }
