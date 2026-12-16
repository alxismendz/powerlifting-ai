"""Peso muerto (vista frontal): características por repetición."""
from __future__ import annotations

from core.biomechanics.phases import Repetition
from core.evaluation.extractors import FeatureExtractor


class DeadliftFrontalFeatures(FeatureExtractor):
    def extract(self, rep: Repetition) -> dict[str, float | None]:
        top = self.sample_at(rep, rep.turn_t)  # instante de máxima altura de la cadera
        pull = [s for s in rep.samples if s["t"] <= rep.turn_t]
        return {
            "hip_height_at_lockout": top.get("hip_height"),
            "max_knee_valgus": self.extreme_in(pull, "knee_valgus", max),
            "min_knee_width_ratio": self.extreme_in(pull, "knee_width_ratio", min),
            "max_shoulder_tilt": self.extreme_in(pull, "shoulder_tilt", max),
            "max_hip_tilt": self.extreme_in(pull, "hip_tilt", max),
            "max_bar_tilt": self.extreme_in(pull, "bar_tilt", max),
            "max_hip_shift": self.extreme_in(pull, "hip_shift", max),
            "ascent_reversal": self.reversal(pull, "wrist_y_norm"),
        }
