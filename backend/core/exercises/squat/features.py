"""Sentadilla: características por repetición (entrada de las reglas).

``knee_angle_start`` y ``knee_angle_end`` son el ángulo de rodilla máximo en
la posición inicial (ventana previa al descenso) y en la posición final
(ventana tras el ascenso). Si una ventana no tiene muestras (p. ej. la sesión
empezó a mitad del movimiento) valen ``None`` y la regla queda
``no_evaluable``. Corrige P1/E5: antes se tomaban del fotograma que cruzaba
el umbral del contador.
"""
from __future__ import annotations

from core.biomechanics.phases import Repetition
from core.evaluation.extractors import FeatureExtractor


class SquatFeatures(FeatureExtractor):
    def extract(self, rep: Repetition) -> dict[str, float | None]:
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
            "knee_angle_start": self.extreme_in(rep.pre_samples, "knee_angle", max),
            "knee_angle_end": self.extreme_in(rep.post_samples, "knee_angle", max),
            "ascent_reversal": reversal,
        }
