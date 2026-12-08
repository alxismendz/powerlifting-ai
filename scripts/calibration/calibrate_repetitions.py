"""Calibra los umbrales del contador (high, low) con conteos anotados.

* Sentadilla: RepCount parte A (etiquetas ``squat`` y ``squant``), conteo y
  ciclos. Calibración = train + valid; prueba = test (divisiones oficiales).
  Como varios clips salen del mismo video de YouTube en distintas divisiones,
  también se informa la prueba sin los clips que comparten origen con la
  calibración, y una referencia trivial (predecir siempre la mediana).
* Peso muerto: MyDeadlift (una repetición por video). Calibración = sujetos
  01, 02, 03, 05 y 06; prueba = sujetos 04 y 07 (división de los autores).
* Press de banca: no se encontró un dataset público con repeticiones
  anotadas; el contador queda sin calibrar.

La señal se obtiene reproduciendo la caché de puntos con el mismo filtro y
el mismo módulo del ejercicio que el streaming. El criterio de selección
está en ``core/calibration/counter_search.py``. Este script NO modifica
``config.yaml``: escribe un informe con el par elegido y sus métricas.

Uso::

    python scripts/calibration/calibrate_repetitions.py squat
    python scripts/calibration/calibrate_repetitions.py deadlift
"""
from __future__ import annotations

import argparse
import json

import numpy as np
from _common import PROCESSED, original_dir, write_report

from core.calibration import cache, counter_search, datasets
from core.calibration.counter_search import SignalSeries
from core.exercises.registry import create_analyzer, load_config

SOURCES = {"squat": "repcount_a", "deadlift": "mydeadlift"}
RANGES = {  # (low_min, low_max, high_min, high_max) en grados: solo delimitan la búsqueda
    "squat": (40, 150, 90, 180),
    "deadlift": (40, 150, 100, 180),
}


def _signal(exercise: str, frames: list[cache.RawFrame]) -> tuple[np.ndarray, np.ndarray]:
    cfg = load_config(exercise)
    analyzer = create_analyzer(exercise, cfg)
    out = cache.replay(frames, analyzer)
    v = [a.metrics.get(cfg.signal) for a in out]
    return np.array([fr.t for fr in frames]), np.array([np.nan if x is None else x for x in v], float)


def _load(exercise: str) -> list[tuple[str, SignalSeries]]:
    dataset = SOURCES[exercise]
    base = PROCESSED / dataset / "landmarks"
    series = []
    if dataset == "repcount_a":
        ann = {f"{v.split}_{v.path.stem}": v for v in datasets.load_repcount(original_dir(dataset))
               if v.path and datasets.is_repcount_squat(v.action)}
    for d in sorted(base.glob("*")):
        if not (d / "raw_landmarks.jsonl").exists():
            continue
        meta = json.loads((d / "meta.json").read_text(encoding="utf-8"))
        frames = cache.read_cache(d)
        t, v = _signal(exercise, frames)
        if dataset == "repcount_a":
            a = ann.get(d.name)
            if a is None:
                continue
            last = len(frames) - 1
            cycles = [(t[min(s, last)], t[min(e, last)]) for s, e in a.cycles]
            split = "test" if a.split == "test" else "calibration"
            # group = origen (ID de YouTube) si se conoce, para detectar fuga entre conjuntos.
            series.append((split, SignalSeries(d.name, t, v, a.count, cycles, group=a.origin or d.name,
                                                  has_intervals=True)))
        else:
            split = "test" if meta["split"] == "test" else "calibration"
            series.append((split, SignalSeries(d.name, t, v, 1, [], group=meta["subject"])))
    return series


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("exercise", choices=sorted(SOURCES))
    ap.add_argument("--step", type=float, default=5.0, help="paso de la rejilla en grados")
    ap.add_argument("--min-gap", type=float, default=10.0, help="separación mínima high - low (histéresis)")
    a = ap.parse_args()
    cfg = load_config(a.exercise)
    data = _load(a.exercise)
    cal = [s for k, s in data if k == "calibration"]
    test = [s for k, s in data if k == "test"]
    if not cal or not test:
        raise SystemExit(f"Faltan datos: calibración={len(cal)}, prueba={len(test)}. ¿Se ejecutó extract_landmarks.py?")
    if a.exercise == "deadlift":
        overlap = {s.group for s in cal} & {s.group for s in test}
        assert not overlap, f"Fuga de sujetos entre conjuntos: {overlap}"
    lo_min, lo_max, hi_min, hi_max = RANGES[a.exercise]
    best, results = counter_search.search(
        cal, counter_search.grid(lo_min, lo_max, a.step), counter_search.grid(hi_min, hi_max, a.step),
        cfg.rest_high, cfg.min_duration_s, a.min_gap,
    )
    test_eval = counter_search.evaluate(test, best["high"], best["low"], cfg.rest_high, cfg.min_duration_s)
    # Evaluación adicional sin los clips de prueba que comparten origen con calibración.
    shared = {s.group for s in cal} & {s.group for s in test}
    clean = [s for s in test if s.group not in shared]
    clean_eval = counter_search.evaluate(clean, best["high"], best["low"], cfg.rest_high, cfg.min_duration_s) \
        if clean else None
    # Referencia trivial: predecir siempre la mediana del conteo de calibración.
    med = int(np.median([s.gt_count for s in cal]))
    from core.calibration.metrics import count_errors
    baseline = count_errors([med] * len(test), [s.gt_count for s in test])
    valid = [np.isfinite(s.value).mean() for s in cal + test]
    report = {
        "exercise": a.exercise, "dataset": SOURCES[a.exercise], "signal": cfg.signal, "rest_high": cfg.rest_high,
        "min_duration_s": cfg.min_duration_s, "previous": {"high": cfg.high, "low": cfg.low},
        "videos": {"calibration": len(cal), "test": len(test)},
        "signal_valid_rate_mean": round(float(np.mean(valid)), 4),
        "selected": {"high": best["high"], "low": best["low"]},
        "calibration": {"count": best["count"], "intervals": best["intervals"]},
        "test": {"count": test_eval["count"], "intervals": test_eval["intervals"]},
        "test_without_shared_origin": None if clean_eval is None else {
            "videos": len(clean), "excluded": sorted(s.name for s in test if s.group in shared),
            "note": ("Solo excluye orígenes compartidos CONOCIDOS (filename_mapping.xlsx cubre los clips stu*); "
                     "los clips sin origen conocido (squant) se mantienen: no es una prueba libre de fuga."),
            "unknown_origin_test_videos": sum(1 for s in clean if s.group == s.name),
            "count": clean_eval["count"], "intervals": clean_eval["intervals"]},
        "baseline_constant_median": {"prediction": med, "test": baseline},
        "test_per_video": test_eval["per_video"],
        "grid_top10": results[:10],
        "search": {"step": a.step, "min_gap": a.min_gap, "ranges": RANGES[a.exercise],
                   "criterion": "MAE de conteo, luego F1 de intervalos, luego mayor histéresis"},
    }
    write_report(f"counter_{a.exercise}", report)
    print(f"Elegido high={best['high']} low={best['low']} | calibración {best['count']} | prueba {test_eval['count']}")
    print(f"Prueba sin origen compartido: {report['test_without_shared_origin']and report['test_without_shared_origin']['count']}"
          f" | referencia constante ({med}): {baseline}")


if __name__ == "__main__":
    main()
