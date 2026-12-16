"""Sentadilla (vista frontal): características por repetición."""
from __future__ import annotations

from core.biomechanics.phases import Repetition
from core.evaluation.extractors import FeatureExtractor


class SquatFrontalFeatures(FeatureExtractor):
    def extract(self, rep: Repetition) -> dict[str, float | None]:
        ascent = [s for s in rep.samples if s["t"] >= rep.turn_t]
        return {
            "min_hip_height": self.extreme(rep, "hip_height", min),
            "max_depth_offset": self.extreme(rep, "depth_offset", max),
            "max_knee_valgus": self.extreme(rep, "knee_valgus", max),
            "min_knee_width_ratio": self.extreme(rep, "knee_width_ratio", min),
            "max_shoulder_tilt": self.extreme(rep, "shoulder_tilt", max),
            "max_hip_tilt": self.extreme(rep, "hip_tilt", max),
            "max_hip_shift": self.extreme(rep, "hip_shift", max),
            "ascent_reversal": self.reversal(ascent, "shoulder_y_norm"),
        }
