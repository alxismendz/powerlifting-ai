"""Calibra el filtro One Euro (min_cutoff, beta) con Penn Action.

Objetivo: el error de posición normalizado frente a la anotación manual.
Ese error incluye a la vez el ruido (que el filtro reduce) y el retraso (que
el filtro introduce), así que un filtro demasiado fuerte también empeora la
métrica. Además se informa el temblor y el retraso estimado en fotogramas.

Selección sin fuga de datos: se elige con las secuencias de ENTRENAMIENTO de
Penn Action (indicador ``train`` del dataset) y se informa en las de PRUEBA.
Se recomienda cambiar ``SignalConfig`` solo si, en prueba: el IC bootstrap
del 95 % de la mejora excluye el cero, la mejora relativa es ≥ 1 %, el
temblor no empeora y el valor elegido no está en el borde de la rejilla.
Se informa por ejercicio y en total.

Uso::

    python scripts/calibration/calibrate_filters.py
"""
from __future__ import annotations

import argparse
from dataclasses import replace

import numpy as np
from _common import write_report
from _penn import load_pairs

from core.calibration import metrics, penn_eval
from core.pipeline import SignalConfig

MIN_CUTOFF = [0.3, 0.5, 1.0, 1.5, 2.0, 3.0, 5.0]
BETA = [0.0, 0.005, 0.01, 0.02, 0.05, 0.1, 0.2, 0.5]
MIN_RELATIVE_GAIN = 0.01  # mejora mínima del error, relativa al filtro actual


def _seq_metrics(seq, frames, signal: SignalConfig) -> dict:
    al = penn_eval.align(seq, len(frames))
    frames = frames[: al.n]
    raw = penn_eval.raw_array(frames)
    pred = penn_eval.smoothed_array(frames, signal)
    mask = penn_eval.flip_mask(raw, al.gt, al.visible)
    pred = penn_eval.apply_flip(pred, mask)
    err = penn_eval.position_error(pred, al)
    s = float(np.nanmedian(al.scale)) if np.isfinite(al.scale).any() else np.nan
    jit = [v for j in range(pred.shape[1]) if (v := metrics.jitter(pred[:, j], s)) is not None]
    lags = []
    for j in range(pred.shape[1]):
        for c in (0, 1):
            v = metrics.lag_frames(pred[:, j, c], np.where(al.visible[:, j], al.gt[:, j, c], np.nan))
            if v is not None:
                lags.append(v)
    ok, tot = metrics.pck(pred, al.gt, al.visible, al.scale, 0.1)
    return {"error": float(np.nanmean(err)) if np.isfinite(err).any() else np.nan,
            "jitter": float(np.mean(jit)) if jit else np.nan,
            "lag": float(np.median(lags)) if lags else np.nan, "pck01": (ok, tot)}


def _aggregate(rows: list[dict]) -> dict:
    ok = sum(r["pck01"][0] for r in rows)
    tot = sum(r["pck01"][1] for r in rows)
    return {"error": round(float(np.nanmean([r["error"] for r in rows])), 5),
            "jitter": round(float(np.nanmean([r["jitter"] for r in rows])), 5),
            "lag_frames": round(float(np.nanmedian([r["lag"] for r in rows])), 2),
            "pck@0.1": round(ok / tot, 4) if tot else None}


def _bootstrap(diff: np.ndarray, n: int = 2000, seed: int = 7) -> tuple[float, float]:
    rng = np.random.default_rng(seed)
    d = diff[~np.isnan(diff)]
    means = [rng.choice(d, d.size).mean() for _ in range(n)]
    return float(np.percentile(means, 2.5)), float(np.percentile(means, 97.5))


def _calibrate(pairs, base: SignalConfig) -> dict:
    split = {"train": [(s, f) for s, f, _ in pairs if s.train], "test": [(s, f) for s, f, _ in pairs if not s.train]}
    if not split["train"] or not split["test"]:
        return {"error": "Se necesitan secuencias de entrenamiento y de prueba"}
    grid = []
    for mc in MIN_CUTOFF:
        for b in BETA:
            sig = replace(base, one_euro_min_cutoff=mc, one_euro_beta=b)
            rows = [_seq_metrics(s, f, sig) for s, f in split["train"]]
            grid.append({"min_cutoff": mc, "beta": b, **_aggregate(rows)})
    grid.sort(key=lambda r: r["error"])
    best = grid[0]
    best_sig = replace(base, one_euro_min_cutoff=best["min_cutoff"], one_euro_beta=best["beta"])
    # Referencia sin filtro: min_cutoff muy alto deja pasar la señal casi intacta.
    nofilter = replace(base, one_euro_min_cutoff=1e6, one_euro_beta=0.0)

    test, per_seq = {}, {}
    for name, sig in (("actual", base), ("elegido", best_sig), ("sin_filtro", nofilter)):
        rows = [_seq_metrics(s, f, sig) for s, f in split["test"]]
        test[name] = _aggregate(rows)
        per_seq[name] = np.array([r["error"] for r in rows])
    diff = per_seq["actual"] - per_seq["elegido"]  # > 0: el elegido reduce el error
    valid = diff[np.isfinite(diff)]
    lo, hi = _bootstrap(valid)
    mean = float(valid.mean())
    rel = mean / test["actual"]["error"] if test["actual"]["error"] else 0.0
    on_edge = best["min_cutoff"] in (MIN_CUTOFF[0], MIN_CUTOFF[-1]) or best["beta"] in (BETA[0], BETA[-1])
    checks = {
        "ci95_excludes_zero": lo > 0,
        "relative_error_reduction_ge_1pct": rel >= MIN_RELATIVE_GAIN,
        "jitter_not_worse": test["elegido"]["jitter"] <= test["actual"]["jitter"],
        "not_on_grid_edge": not on_edge,
    }
    return {
        "train_sequences": len(split["train"]), "test_sequences": len(split["test"]),
        "selected_on_train": best, "grid_train_top10": grid[:10], "test": test,
        "test_error_reduction": {"mean": round(mean, 5), "relative": round(rel, 4),
                                 "ci95": [round(lo, 5), round(hi, 5)],
                                 "sequences_compared": int(valid.size),
                                 "sequences_improved": round(float((valid > 0).mean()), 4)},
        "checks": checks, "recommend_change": all(checks.values()),
    }


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.parse_args()
    pairs = load_pairs()
    base = SignalConfig()
    groups = {"total": pairs}
    for ex in sorted({s.action for s, _, _ in pairs}):
        groups[ex] = [p for p in pairs if p[0].action == ex]
    report = {
        "dataset": "penn_action", "current": {"min_cutoff": base.one_euro_min_cutoff, "beta": base.one_euro_beta},
        "excluded_zero_bbox_frames": sum(penn_eval.align(s, len(f)).invalid_scale_frames for s, f, _ in pairs),
        "groups": {k: _calibrate(v, base) for k, v in groups.items()},
        "notes": ["Error = distancia media / max(ancho, alto) del cuadro de la persona, solo puntos visibles; "
                  "se excluyen los fotogramas con cuadro de tamaño 0.",
                  "Se recomienda cambiar solo si se cumplen las cuatro comprobaciones de 'checks'. Las de mejora "
                  "relativa ≥ 1 %, temblor no peor y no estar en el borde de la rejilla se añadieron el 01/12/2026 "
                  "después de la primera ejecución, al ver mejoras de 0,0008 con más temblor.",
                  "Penn Action no publica la frecuencia de muestreo; se asumió 30 fps (afecta a beta y min_cutoff).",
                  "La división train/test de Penn Action es por video; el dataset no identifica sujetos."],
    }
    write_report("filters_penn_action", report)
    for k, g in report["groups"].items():
        if "selected_on_train" in g:
            sel = g["selected_on_train"]
            print(f"{k}: elegido {sel['min_cutoff']}/{sel['beta']} | {g['test_error_reduction']} | "
                  f"{g['checks']} -> ¿cambiar? {g['recommend_change']}")


if __name__ == "__main__":
    main()
