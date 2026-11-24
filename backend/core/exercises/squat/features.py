"""Sentadilla: características por repetición (entrada de las reglas).

``knee_angle_start`` y ``knee_angle_end`` se toman hoy del primer y del
último fotograma de la repetición, que coinciden con el cruce del umbral del
contador: no miden el bloqueo real (problema P1, se corrige en la etapa 8).
"""
from __future__ import annotations

from core.biomechanics.phases import Repetition
from core.evaluation.extractors import FeatureExtractor


class SquatFeatures(FeatureExtractor):
    def extract(self, rep: Repetition) -> dict[str, float | None]:
        first = rep.samples[0] if rep.samples else {}
        last = rep.samples[-1] if rep.samples else {}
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
