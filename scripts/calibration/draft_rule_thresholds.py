"""Umbrales BORRADOR de las reglas técnicas (y del contador de press de banca).

Pedido del autor (2026-12-01): completar todos los umbrales para tener un
borrador del sistema final. Ningún valor de este script está validado: solo
resume datos disponibles con políticas fijadas ANTES de ver los resultados.

Fuentes de repeticiones de referencia (se asumen ejecuciones correctas; no hay
juez que lo confirme):
* sentadilla: grabaciones propias del Redmi 13 (``landmarks.jsonl`` ya
  filtrados por el servidor; se usan sin volver a suavizar), solo sesiones de
  perfil que se pasen con ``--squat-sessions``;
* press de banca: Penn Action, clase ``bench_press`` (caché de landmarks crudos);
* peso muerto: MyDeadlift (caché de landmarks crudos).

Políticas (pre-fijadas):
* geométricas (la propia definición del criterio fija el límite, sin margen):
  ``squat_depth > 0``, ``bench_elbow_depth >= 0``, ``deadlift_shoulders_back <= 0``;
* bloqueo (``>=``): percentil 5 de la referencia, redondeado hacia abajo al grado;
* "sin descenso" (``<=``): percentil 95 de la referencia (piso de ruido);
* biomecánicas de máximo (``<=``): percentil 95 de la referencia;
* pausa del press de banca: Penn Action no tiene pausa reglamentaria (rebote),
  así que no sirve de referencia. Se usa el mínimo detectable: 2 intervalos
  entre fotogramas a la mediana de FPS medida en vivo (``--live-fps``). Es un
  límite de detección, no la definición de pausa.
* ``pause_max_wrist_speed``: mediana de |vy| de la muñeca en ±2 fotogramas del
  punto crítico (ángulo de codo mínimo) en Penn Action;
* contador de press de banca (ángulo de codo): con el mínimo (p5) y el máximo
  (p95) de cada clip, ``low = med_min + 0,3·rango`` y ``high = med_max − 0,3·rango``,
  redondeados a 5°.

Uso (en la laptop, desde la raíz del repo):
    python scripts/calibration/draft_rule_thresholds.py \
        --squat-sessions d8a91d77-... 65ec2011-... 9590b2f7-... --live-fps 7.5
"""
from __future__ import annotations

import argparse
import json
import math
from dataclasses import replace
from pathlib import Path

import numpy as np
from _common import DATASETS, PROCESSED, write_report

from core.biomechanics.filters import SmoothedPoint
from core.calibration import cache
from core.exercises.registry import create_analyzer, load_config

GEOMETRIC = {"squat_depth": 0.0, "bench_elbow_depth": 0.0, "deadlift_shoulders_back": 0.0}
LOCKOUT = {"squat_lockout_start", "squat_lockout_end", "bench_lockout",
           "deadlift_knee_lockout", "deadlift_hip_lockout"}
NOISE_FLOOR = {"squat_no_downward_movement", "deadlift_no_downward_movement"}
BIOMECH_MAX = {"squat_trunk_inclination", "bench_symmetry"}


def _redmi_frames(path: Path) -> list[tuple[float, dict[str, SmoothedPoint]]]:
    out = []
    for line in path.read_text(encoding="utf-8").splitlines():
        if not line.strip():
            continue
        d = json.loads(line)
        w, h = d["image"]["w"], d["image"]["h"]
        pts = {} if not d.get("detected") else {
            n: SmoothedPoint(v[0] * w, v[1] * h, v[2], bool(v[3])) for n, v in d["landmarks"].items()
        }
        out.append((float(d["t"]), pts))
    return out


def _reps_redmi(cfg, sessions: list[str]) -> list[dict]:
    reps = []
    for sid in sessions:
        an = create_analyzer(cfg.id, cfg)
        for t, pts in _redmi_frames(DATASETS / "raw" / sid / "landmarks.jsonl"):
            an.process(pts, t)
        an.flush()
        reps += [{**r, "source": sid} for r in an.rep_results]
    return reps


def _caches(dataset: str, action: str | None = None) -> list[Path]:
    out = []
    for d in sorted((PROCESSED / dataset / "landmarks").glob("*")):
        meta_p = d / "meta.json"
        if not (d / "raw_landmarks.jsonl").exists() or not meta_p.exists():
            continue
        if action and json.loads(meta_p.read_text(encoding="utf-8")).get("action") != action:
            continue
        out.append(d)
    return out


def _reps_cached(cfg, dirs: list[Path]) -> list[dict]:
    reps = []
    for d in dirs:
        an = create_analyzer(cfg.id, cfg)
        cache.replay(cache.read_cache(d), an)
        reps += [{**r, "source": d.name} for r in an.rep_results]
    return reps


def _bench_counter(dirs: list[Path]) -> tuple[float, float, dict]:
    cfg = load_config("bench_press")
    mins, maxs = [], []
    for d in dirs:
        out = cache.replay(cache.read_cache(d), create_analyzer("bench_press", cfg))
        v = np.array([a.metrics.get(cfg.signal) for a in out], dtype=float)
        v = v[np.isfinite(v)]
        if v.size >= 10:
            mins.append(np.percentile(v, 5))
            maxs.append(np.percentile(v, 95))
    lo, hi = float(np.median(mins)), float(np.median(maxs))
    rng = hi - lo
    low = 5 * round((lo + 0.3 * rng) / 5)
    high = 5 * round((hi - 0.3 * rng) / 5)
    return high, low, {"clips": len(mins), "median_min": lo, "median_max": hi}


def _wrist_speed(dirs: list[Path], cfg) -> float | None:
    vals = []
    for d in dirs:
        out = cache.replay(cache.read_cache(d), create_analyzer("bench_press", cfg))
        elbow = np.array([a.metrics.get("elbow_angle") for a in out], dtype=float)
        vy = np.array([a.metrics.get("wrist_vy") for a in out], dtype=float)
        if not np.isfinite(elbow).any():
            continue
        i = int(np.nanargmin(elbow))
        win = vy[max(0, i - 2): i + 3]
        vals += [abs(x) for x in win if np.isfinite(x)]
    return float(np.median(vals)) if vals else None


def _draft(rule, values: list[float]) -> tuple[float | None, str]:
    if rule.id in GEOMETRIC:
        return GEOMETRIC[rule.id], "geométrico (definición del criterio, sin margen)"
    if not values:
        return None, "sin datos de referencia"
    if rule.id in LOCKOUT:
        return float(math.floor(np.percentile(values, 5))), f"p5 de {len(values)} repeticiones"
    if rule.id in NOISE_FLOOR:
        return round(float(np.percentile(values, 95)), 3), f"p95 de {len(values)} repeticiones (ruido)"
    if rule.id in BIOMECH_MAX:
        return round(float(np.percentile(values, 95)), 1), f"p95 de {len(values)} repeticiones"
    return None, "sin política"


def _describe(values: list[float]) -> dict | None:
    if not values:
        return None
    a = np.array(values, float)
    return {"n": int(a.size), **{f"p{q}": round(float(np.percentile(a, q)), 3) for q in (5, 25, 50, 75, 95)}}


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--squat-sessions", nargs="+", required=True, help="IDs de sesión de perfil (datasets/raw)")
    ap.add_argument("--live-fps", type=float, required=True, help="Mediana de FPS medida en vivo")
    a = ap.parse_args()

    report: dict = {"policy": __doc__, "exercises": {}}
    penn = _caches("penn_action", "bench_press")
    bench_cfg = load_config("bench_press")
    high, low, counter_info = _bench_counter(penn)
    vmax = _wrist_speed(penn, bench_cfg)
    bench_cfg = replace(bench_cfg, high=float(high), low=float(low),
                        params={**bench_cfg.params, "pause_max_wrist_speed": vmax})
    sources = {
        "squat": (load_config("squat"), lambda c: _reps_redmi(c, a.squat_sessions)),
        "bench_press": (bench_cfg, lambda c: _reps_cached(c, penn)),
        "deadlift": (load_config("deadlift"), lambda c: _reps_cached(c, _caches("mydeadlift"))),
    }
    for ex, (cfg, get_reps) in sources.items():
        reps = get_reps(cfg)
        ex_rep: dict = {"reps": len(reps), "sources": sorted({r["source"] for r in reps}), "rules": {}}
        if ex == "bench_press":
            ex_rep["counter_draft"] = {"high": high, "low": low, **counter_info}
            ex_rep["pause_max_wrist_speed_draft"] = vmax
        for rule in cfg.rules:
            vals = [r["features"].get(rule.feature) for r in reps]
            vals = [float(v) for v in vals if v is not None and math.isfinite(v)]
            if rule.id == "bench_pause":
                thr = round(2.0 / a.live_fps, 2)
                how = f"mínimo detectable: 2 intervalos a {a.live_fps} FPS (no es la definición de pausa)"
            else:
                thr, how = _draft(rule, vals)
            ex_rep["rules"][rule.id] = {"feature": rule.feature, "comparator": rule.comparator,
                                        "draft_threshold": thr, "policy": how, "reference": _describe(vals)}
        report["exercises"][ex] = ex_rep
        print(f"\n== {ex}: {len(reps)} repeticiones de referencia")
        for rid, r in ex_rep["rules"].items():
            print(f"  {rid:32s} {r['comparator']:>2} {r['draft_threshold']}   ({r['policy']})")
    print(f"\nContador press de banca (borrador): high={high} low={low}; pausa |vy|<= {vmax}")
    write_report("draft_rule_thresholds", report)


if __name__ == "__main__":
    main()
