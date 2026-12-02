"""Búsqueda de umbrales del contador sobre señales ya extraídas.

Se usa el mismo ``RepetitionCounter`` del sistema. Criterio de selección, en
este orden (fijado antes de ver los resultados de prueba):

1. menor error absoluto medio de conteo en el conjunto de CALIBRACIÓN;
2. a igualdad, mayor F1 de intervalos (si hay intervalos anotados);
3. a igualdad, mayor separación ``high - low`` (más histéresis, más robusto).

El conjunto de PRUEBA solo se evalúa una vez, con el par elegido.
"""
from __future__ import annotations

from collections.abc import Iterable, Sequence
from dataclasses import dataclass, field

import numpy as np

from core.biomechanics.phases import RepetitionCounter
from core.calibration.metrics import count_errors, match_intervals, prf


@dataclass
class SignalSeries:
    name: str
    t: np.ndarray                     # segundos
    value: np.ndarray                 # señal del contador (NaN si no evaluable)
    gt_count: int
    gt_cycles_s: list[tuple[float, float]] = field(default_factory=list)
    group: str = ""                   # sujeto (o video si no hay sujeto)
    # True si el dataset anota los intervalos, aunque el video tenga 0
    # repeticiones (sus detecciones son falsos positivos). False si el
    # dataset no anota intervalos (MyDeadlift): no entra en P/R/F1.
    has_intervals: bool = False


def run_counter(s: SignalSeries, high: float, low: float, rest_high: bool,
                min_duration_s: float) -> list[tuple[float, float]]:
    c = RepetitionCounter(high, low, rest_high, min_duration_s)
    for t, v in zip(s.t, s.value, strict=True):
        c.update(None if np.isnan(v) else float(v), float(t))
    c.flush()
    return [(r.start_t, r.end_t) for r in c.reps]


def evaluate(series: Sequence[SignalSeries], high: float, low: float, rest_high: bool,
             min_duration_s: float) -> dict:
    preds, tp, fp, fn, with_cycles = [], 0, 0, 0, 0
    for s in series:
        reps = run_counter(s, high, low, rest_high, min_duration_s)
        preds.append(len(reps))
        if s.has_intervals:
            with_cycles += 1
            a, b, c = match_intervals(reps, s.gt_cycles_s)
            tp, fp, fn = tp + a, fp + b, fn + c
    out = {"high": high, "low": low, "count": count_errors(preds, [s.gt_count for s in series])}
    out["intervals"] = prf(tp, fp, fn) if with_cycles else None
    out["per_video"] = [{"name": s.name, "gt": s.gt_count, "pred": p} for s, p in zip(series, preds, strict=True)]
    return out


def grid(lo: float, hi: float, step: float) -> list[float]:
    return [round(float(v), 3) for v in np.arange(lo, hi + 1e-9, step)]


def search(series: Sequence[SignalSeries], lows: Iterable[float], highs: Iterable[float],
           rest_high: bool, min_duration_s: float, min_gap: float = 5.0) -> tuple[dict, list[dict]]:
    highs = list(highs)
    results = []
    for low in lows:
        for high in highs:
            if high - low < min_gap:
                continue
            r = evaluate(series, high, low, rest_high, min_duration_s)
            r.pop("per_video")
            results.append(r)
    if not results:
        raise ValueError("La rejilla no produjo ningún par (high, low) válido")

    def key(r: dict):
        f1 = (r["intervals"] or {}).get("f1") or 0.0
        return (r["count"]["mae"], -f1, -(r["high"] - r["low"]))

    results.sort(key=key)
    return results[0], results
