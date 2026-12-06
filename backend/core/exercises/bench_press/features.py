"""Press de banca: características por repetición.

``elbow_angle_end`` es el ángulo de codo máximo en la posición final
(ventana tras el ascenso), no el del fotograma que cruza el umbral (P1/E5).
"""
from __future__ import annotations

from statistics import median

from core.biomechanics.phases import Repetition
from core.evaluation.extractors import FeatureExtractor


def _reference(rep: Repetition, key: str) -> float | None:
    """Posición de partida: mediana del reposo previo (brazos extendidos) o,
    si no lo hay, de las primeras muestras de la repetición."""
    vals = [s[key] for s in rep.pre_samples if s.get(key) is not None]
    if not vals:
        vals = [s[key] for s in rep.samples[:3] if s.get(key) is not None]
    return median(vals) if vals else None


def _max_rise(rep: Repetition, key: str) -> float | None:
    """Máxima subida respecto a la posición de partida (y crece hacia abajo)."""
    ref = _reference(rep, key)
    vals = [s[key] for s in rep.samples if s.get(key) is not None]
    if ref is None or not vals:
        return None
    return max(0.0, max(ref - v for v in vals))


def _max_shift(rep: Repetition, kx: str, ky: str) -> float | None:
    """Máximo desplazamiento 2D respecto a la posición de partida."""
    rx, ry = _reference(rep, kx), _reference(rep, ky)
    pts = [(s[kx], s[ky]) for s in rep.samples if s.get(kx) is not None and s.get(ky) is not None]
    if rx is None or ry is None or not pts:
        return None
    return max(((x - rx) ** 2 + (y - ry) ** 2) ** 0.5 for x, y in pts)


class BenchPressFeatures(FeatureExtractor):
    def extract(self, rep: Repetition) -> dict[str, float | None]:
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
            "elbow_angle_end": self.extreme_in(rep.post_samples, "elbow_angle", max),
            "max_elbow_below_shoulder": self.extreme(rep, "elbow_below_shoulder", max),
            "max_symmetry_index": self.extreme(rep, "elbow_symmetry_index", max),
            "pause_duration_s": pause,
            # Medidas de referencia, sin veredicto (umbral null en config.yaml):
            # pies apoyados (subida del talón) y quietos (desplazamiento), en
            # longitudes de pierna; cadera sobre el banco (subida de la cadera),
            # en longitudes de tronco. Aproximaciones 2D: no ven el contacto real.
            "max_foot_rise": _max_rise(rep, "foot_y_norm"),
            "max_foot_shift": _max_shift(rep, "foot_x_norm", "foot_y_norm"),
            "max_hip_rise": _max_rise(rep, "hip_y_norm"),
        }
