"""Peso muerto: características por repetición."""
from __future__ import annotations

from core.biomechanics.phases import Repetition
from core.evaluation.extractors import FeatureExtractor


class DeadliftFeatures(FeatureExtractor):
    def extract(self, rep: Repetition) -> dict[str, float | None]:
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
