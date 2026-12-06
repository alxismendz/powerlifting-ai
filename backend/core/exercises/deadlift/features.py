"""Peso muerto: características por repetición."""
from __future__ import annotations

from core.biomechanics.phases import Repetition
from core.evaluation.extractors import FeatureExtractor


class DeadliftFeatures(FeatureExtractor):
    def extract(self, rep: Repetition) -> dict[str, float | None]:
        top = self.sample_at(rep, rep.turn_t)  # instante de máxima extensión de cadera
        # Tirón: desde que sale del suelo hasta la máxima extensión de cadera.
        ascent = [s for s in rep.samples if s["t"] <= rep.turn_t]
        # Bajada de la barra durante la subida, remuestreada a frecuencia fija.
        reversal = self.reversal(ascent, "wrist_y_norm")
        return {
            "max_hip_angle": self.extreme(rep, "hip_angle", max),
            "knee_angle_at_lockout": top.get("knee_angle"),
            "hip_angle_at_lockout": top.get("hip_angle"),
            "shoulder_ahead_at_lockout": top.get("shoulder_ahead_of_bar"),
            "ascent_reversal": reversal,
            # Rodillas por delante de la punta del pie (máximo del tirón).
            "max_knee_forward": self.extreme_in(ascent, "knee_forward", max),
            # Espalda redondeada (aproximaciones 2D; ver métricas).
            "min_back_angle": self.extreme_in(ascent, "back_angle", min),
            "max_back_deviation": self.extreme_in(ascent, "back_deviation", max),
        }
