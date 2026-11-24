"""Press de banca: características por repetición.

``elbow_angle_end`` se toma del último fotograma de la repetición (cruce del
umbral del contador), no del bloqueo real: problema P1, etapa 8.
"""
from __future__ import annotations

from core.biomechanics.phases import Repetition
from core.evaluation.extractors import FeatureExtractor


class BenchPressFeatures(FeatureExtractor):
    def extract(self, rep: Repetition) -> dict[str, float | None]:
        last = rep.samples[-1] if rep.samples else {}
        pause = None
        vmax = self.params.get("pause_max_wrist_speed")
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
