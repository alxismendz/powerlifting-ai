"""Calibra las reglas de errores del peso muerto con MyDeadlift y recalcula 'sin descenso'.

Política (fijada antes de ver los resultados, 2026-12-05):
* Peso muerto (MyDeadlift, 1 repetición por video, etiquetas correct /
  knees_beyond_toes / rounded_back). Entrenamiento = sujetos 01, 02, 03, 05, 06;
  prueba = sujetos 04 y 07 (división de los autores). Para cada error se elige,
  solo con entrenamiento, el umbral que maximiza la exactitud equilibrada entre
  "correcto" y ese error; en empate, el más permisivo (menos falsos "no cumple"
  en correctos). Espalda redondeada: dos aproximaciones candidatas
  (``min_back_angle``, "no cumple" si < umbral; ``max_back_deviation``, si >
  umbral); se elige la de mayor exactitud equilibrada en entrenamiento. La
  prueba se evalúa una sola vez.
* "Sin descenso" (``ascent_reversal``): la medida depende de los FPS (se
  comprueba con Penn Action, sentadilla, completo a ~30 FPS frente a un
  fotograma de cada 4, ~7,5 FPS). Por eso el umbral se calcula a la frecuencia
  de la app (p95, como en docs/11): peso muerto = MyDeadlift reducido a ~7,5 FPS;
  sentadilla = sesiones laterales propias del Redmi 13 (ya a esa frecuencia).
  Fuera de 3-12 FPS la regla queda "no evaluable" (core/evaluation/extractors).

Uso: python scripts/calibration/calibrate_deadlift_faults.py [--data <repo con datasets y data>]
"""
from __future__ import annotations

import argparse
import json
import sqlite3
from dataclasses import replace
from pathlib import Path

import numpy as np
from _common import DATASETS, ROOT, write_report

from core.biomechanics.filters import SmoothedPoint
from core.calibration import cache
from core.exercises.registry import create_analyzer, load_config

TRAIN = {"01", "02", "03", "05", "06"}
TEST = {"04", "07"}
OWN_LATERAL = ["d8a91d77", "9590b2f7", "1b4aea4e", "181451f3", "1b8593b3", "76f7c38c", "8eebca8d", "4c34342f",
               "34445d60", "5550a6b3", "a81b8633", "76dbbf4a", "a83b64d3", "f090d4d0", "c3d28088", "c57a1d42",
               "f429f10f", "b11e12f2"]


def balanced_accuracy(ok_vals, bad_vals, thr, fail_if_greater):
    def fails(v):
        return v > thr if fail_if_greater else v < thr
    spec = np.mean([not fails(v) for v in ok_vals]) if ok_vals else float("nan")
    sens = np.mean([fails(v) for v in bad_vals]) if bad_vals else float("nan")
    return (spec + sens) / 2, float(sens), float(spec)


def choose(ok_vals, bad_vals, fail_if_greater):
    vals = sorted(set(ok_vals + bad_vals))
    cands = [(a + b) / 2 for a, b in zip(vals, vals[1:], strict=False)] or vals
    best = None
    for thr in cands:
        ba, _, _ = balanced_accuracy(ok_vals, bad_vals, thr, fail_if_greater)
        # empate -> más permisivo: mayor umbral si se falla por encima, menor si por debajo
        key = (round(ba, 9), thr if fail_if_greater else -thr)
        if best is None or key > best[0]:
            best = (key, thr)
    return float(best[1])


def deadlift_features(data_root: Path) -> list[dict]:
    cfg = load_config("deadlift")
    rows = []
    for d in sorted((data_root / "processed/mydeadlift/landmarks").glob("*")):
        if not (d / "raw_landmarks.jsonl").exists():
            continue
        m = json.loads((d / "meta.json").read_text(encoding="utf-8"))
        an = create_analyzer("deadlift", cfg)
        cache.replay(cache.read_cache(d), an)
        rep = an.rep_results[0]["features"] if an.rep_results else None
        rows.append({"clip": d.name, "label": m["label"], "subject": m["subject"], "features": rep})
    return rows


def evaluate_fault(rows, fault, feature, fail_if_greater):
    def vals(subjects, label):
        return [r["features"][feature] for r in rows if r["features"] and r["subject"] in subjects
                and r["label"] == label and r["features"].get(feature) is not None]
    thr = choose(vals(TRAIN, "correct"), vals(TRAIN, fault), fail_if_greater)
    out = {"feature": feature, "comparator": "<=" if fail_if_greater else ">=", "threshold": round(thr, 4)}
    for name, subj in (("entrenamiento", TRAIN), ("prueba", TEST)):
        ok, bad = vals(subj, "correct"), vals(subj, fault)
        ba, sens, spec = balanced_accuracy(ok, bad, thr, fail_if_greater)
        other = vals(subj, "rounded_back" if fault == "knees_beyond_toes" else "knees_beyond_toes")
        _, flag_other, _ = balanced_accuracy([], other, thr, fail_if_greater) if other else (0, float("nan"), 0)
        out[name] = {"correctos": len(ok), "con_error": len(bad), "sensibilidad": round(sens, 3),
                     "especificidad": round(spec, 3), "exactitud_equilibrada": round(float(ba), 3),
                     "marca_el_otro_error": round(flag_other, 3) if other else None}
    return out


def legacy_reversal(samples, key):
    vals = [s[key] for s in samples if s.get(key) is not None]
    if len(vals) < 2:
        return None
    best, rev = vals[0], 0.0
    for y in vals[1:]:
        rev, best = max(rev, y - best), min(best, y)
    return rev


def reversal_by_step(data_root: Path, exercise: str, step: int) -> list[float]:
    """Retrocesos (sin filtro de FPS) con un fotograma de cada ``step``."""
    cfg = replace(load_config(exercise), arm_s=0.0, start_in_rest=exercise == "deadlift")
    ds, key = ("penn_action", "shoulder_y_norm") if exercise == "squat" else ("mydeadlift", "wrist_y_norm")
    out = []
    for d in sorted((data_root / f"processed/{ds}/landmarks").glob("*")):
        m = json.loads((d / "meta.json").read_text(encoding="utf-8"))
        if (exercise == "squat" and m.get("action") != "squat") or not (d / "raw_landmarks.jsonl").exists():
            continue
        an = create_analyzer(exercise, cfg)
        cache.replay(cache.read_cache(d)[::step], an)
        for rep in an.segmenter.counter.reps:
            part = [s for s in rep.samples if (s["t"] >= rep.turn_t if exercise == "squat" else s["t"] <= rep.turn_t)]
            v = legacy_reversal(part, key)
            if v is not None:
                out.append(v)
    return out


def pct(vals, qs=(50, 90, 95)):
    return {f"p{q}": round(float(np.percentile(vals, q)), 4) for q in qs} if vals else None


def own_squat_reversals(repo: Path) -> list[float]:
    con = sqlite3.connect(f"file:{(repo / 'data/pruebas_etapa6.db').as_posix()}?mode=ro", uri=True)
    rec = {sid[:8]: r for sid, r in con.execute("select id, recording_path from training_sessions")}
    out = []
    for s in OWN_LATERAL:
        if s not in rec or not (repo / "datasets" / rec[s]).exists():
            continue
        an = create_analyzer("squat", load_config("squat"))
        for line in (repo / "datasets" / rec[s]).read_text(encoding="utf-8").splitlines():
            if line.strip():
                dd = json.loads(line)
                w, h = dd["image"]["w"], dd["image"]["h"]
                pts = {} if not dd.get("detected") else {
                    n: SmoothedPoint(v[0] * w, v[1] * h, v[2], bool(v[3])) for n, v in dd["landmarks"].items()}
                an.process(pts, float(dd["t"]))
        an.flush()
        out += [r["features"]["ascent_reversal"] for r in an.rep_results if r["features"].get("ascent_reversal") is not None]
    return out


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--data", type=Path, default=ROOT, help="repo con datasets/ y data/ (por defecto, este)")
    a = ap.parse_args()
    data_root = a.data / "datasets" if a.data != ROOT else DATASETS
    rows = deadlift_features(data_root)
    counted = {lab: sum(1 for r in rows if r["label"] == lab and r["features"]) for lab in
               ("correct", "knees_beyond_toes", "rounded_back")}
    report = {"policy": __doc__, "videos": len(rows), "videos_con_repeticion": counted}
    report["rodillas_adelantadas"] = evaluate_fault(rows, "knees_beyond_toes", "max_knee_forward", True)
    cands = [evaluate_fault(rows, "rounded_back", "min_back_angle", False),
             evaluate_fault(rows, "rounded_back", "max_back_deviation", True)]
    report["espalda_redondeada_candidatas"] = cands
    report["espalda_redondeada_elegida"] = max(cands, key=lambda c: c["entrenamiento"]["exactitud_equilibrada"])["feature"]

    dl30, dl75 = reversal_by_step(data_root, "deadlift", 1), reversal_by_step(data_root, "deadlift", 4)
    sq30, sq75 = reversal_by_step(data_root, "squat", 1), reversal_by_step(data_root, "squat", 4)
    sq_own = own_squat_reversals(a.data)
    report["sin_descenso"] = {
        "dependencia_fps": {"penn_sentadilla_30fps": pct(sq30), "penn_sentadilla_7_5fps": pct(sq75),
                            "mydeadlift_30fps": pct(dl30), "mydeadlift_7_5fps": pct(dl75)},
        "umbral_peso_muerto_p95_7_5fps": round(float(np.percentile(dl75, 95)), 4), "peso_muerto_n": len(dl75),
        "sentadilla_propias_p95": round(float(np.percentile(sq_own, 95)), 4) if sq_own else None,
        "sentadilla_propias_n": len(sq_own),
    }
    write_report("deadlift_faults", report)
    print(json.dumps({k: v for k, v in report.items() if k != "policy"}, indent=1, ensure_ascii=False))


if __name__ == "__main__":
    main()
