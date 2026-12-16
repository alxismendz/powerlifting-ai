"""Press de banca (vista de perfil): características por repetición."""
from __future__ import annotations

from core.biomechanics.phases import Repetition
from core.exercises.bench_press.features import BenchPressFeatures


class BenchPressLateralFeatures(BenchPressFeatures):
    def extract(self, rep: Repetition) -> dict[str, float | None]:
        out = super().extract(rep)
        out.pop("max_symmetry_index", None)  # de perfil no se ven ambos brazos
        bottom = self.sample_at(rep, rep.turn_t)
        xs = [s["wrist_x_norm"] for s in rep.samples if s.get("wrist_x_norm") is not None]
        out["forearm_inclination_bottom"] = bottom.get("forearm_inclination")
        # Recorrido horizontal de la barra (muñeca) en la repetición.
        out["bar_horizontal_travel"] = (max(xs) - min(xs)) if xs else None
        return out
