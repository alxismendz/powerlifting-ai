"""Evalúa las variables biomecánicas del peso muerto con MyDeadlift.

1. Consistencia de los ángulos del sistema con los ángulos publicados por los
   autores (también obtenidos con MediaPipe): rodilla (cadera-rodilla-tobillo),
   cadera (hombro-cadera-rodilla) e inclinación del tronco respecto de la
   vertical. Mide si el sistema calcula lo mismo; NO es una validación frente
   a un sistema de referencia (captura de movimiento), que el dataset no tiene.
2. Capacidad discriminante de descriptores por video frente a las etiquetas
   de los autores (correcto / espalda redondeada / rodillas por delante de la
   punta del pie): AUC en sujetos de calibración y de prueba, y un umbral de
   Youden elegido SOLO con los sujetos de calibración y evaluado en prueba.

Los resultados son experimentales: no crean reglas reglamentarias ni cambian
``config.yaml``.

Uso::

    python scripts/calibration/evaluate_biomechanics.py
"""
from __future__ import annotations

import csv
import json
from collections import defaultdict

import numpy as np
from _common import PROCESSED, original_dir, write_report

from core.calibration import cache, metrics
from core.exercises.registry import create_analyzer
from core.pipeline import SignalConfig

CSV_MAP = {"knee_angle": "Sudut_Lutut", "hip_angle": "Sudut_Pinggul", "trunk_inclination": "Sudut_Punggung_Vertikal"}


def _num(v: str | None) -> float | None:
    if v in (None, ""):
        return None
    return float(v.replace(",", "."))  # el CSV de los autores usa coma decimal


def _authors_angles() -> dict[tuple[str, int], dict[str, float]]:
    """{(video, fotograma desde 1 según el CSV): ángulos}. El CSV usa ';'."""
    out: dict[tuple[str, int], dict[str, float]] = {}
    for p in original_dir("mydeadlift").rglob("*.csv"):
        text = p.read_text(encoding="utf-8-sig")
        delim = csv.Sniffer().sniff(text.splitlines()[0], delimiters=";,\t").delimiter
        r = csv.DictReader(text.splitlines(), delimiter=delim)
        if not r.fieldnames or not set(CSV_MAP.values()) <= set(r.fieldnames):
            continue
        for row in r:
            key = (str(row["Video"]).rsplit(".", 1)[0], int(_num(row["Frame"])))
            out[key] = {k: v for k, c in CSV_MAP.items() if (v := _num(row.get(c))) is not None}
    return out


def _knee_ahead_of_toe(points) -> float | None:
    """(rodilla - punta del pie) en x, en el sentido en que mira la persona,
    normalizado por el muslo. Descriptor experimental de esta evaluación."""
    best = None
    for side in ("left", "right"):
        k, h, toe, heel = (points.get(f"{side}_{j}") for j in ("knee", "hip", "foot_index", "heel"))
        if None in (k, h, toe, heel) or toe.x == heel.x:
            continue
        thigh = float(np.hypot(k.x - h.x, k.y - h.y))
        if thigh <= 0:
            continue
        v = (k.x - toe.x) * (1.0 if toe.x > heel.x else -1.0) / thigh
        best = v if best is None else max(best, v)
    return best


def _youden(pos: list[float], neg: list[float]) -> tuple[float, int]:
    """Umbral que maximiza sensibilidad + especificidad - 1 y su sentido (+1: mayor = error)."""
    best = (-1.0, 0.0, 1)
    for direction in (1, -1):
        for thr in sorted(set(pos + neg)):
            tpr = np.mean([direction * v >= direction * thr for v in pos])
            tnr = np.mean([direction * v < direction * thr for v in neg])
            if tpr + tnr - 1 > best[0]:
                best = (tpr + tnr - 1, thr, direction)
    return best[1], best[2]


def main() -> None:
    authors = _authors_angles()
    # Fotograma del CSV = índice del video + 1 + desfase. Se prueban varios
    # desfases y se informa el de menor error (el CSV empieza en 1 o en 2).
    offsets = (-1, 0, 1, 2)
    diffs: dict[int, dict[str, list[float]]] = {o: defaultdict(list) for o in offsets}
    pairs: dict[int, dict[str, tuple[list[float], list[float]]]] = {o: defaultdict(lambda: ([], [])) for o in offsets}
    videos = []
    for d in sorted((PROCESSED / "mydeadlift" / "landmarks").glob("*")):
        if not (d / "raw_landmarks.jsonl").exists():
            continue
        meta = json.loads((d / "meta.json").read_text(encoding="utf-8"))
        frames = cache.read_cache(d)
        analyzer = create_analyzer("deadlift")
        pts = cache.smooth(frames, SignalConfig())
        series: dict[str, list[float]] = defaultdict(list)
        for i, (p, fr) in enumerate(zip(pts, frames, strict=True)):
            m = analyzer.process(p, fr.t).metrics
            for o in offsets:
                refs = authors.get((d.name, i + 1 + o), {})
                for k in CSV_MAP:
                    ref = refs.get(k)
                    if ref is not None and m.get(k) is not None:
                        diffs[o][k].append(m[k] - ref)
                        pairs[o][k][0].append(m[k])
                        pairs[o][k][1].append(ref)
            for k in ("hip_angle", "knee_angle", "trunk_inclination"):
                if m.get(k) is not None:
                    series[k].append(m[k])
            v = _knee_ahead_of_toe(p)
            if v is not None:
                series["knee_ahead_of_toe"].append(v)
        desc = {
            "min_hip_angle": min(series["hip_angle"], default=None),
            "min_knee_angle": min(series["knee_angle"], default=None),
            "max_trunk_inclination": max(series["trunk_inclination"], default=None),
            "max_knee_ahead_of_toe": max(series["knee_ahead_of_toe"], default=None),
        }
        videos.append({"video": d.name, "label": meta["label"], "subject": meta["subject"],
                       "split": meta["split"], **desc})

    def _mae(o):
        a = [abs(x) for v in diffs[o].values() for x in v]
        return float(np.mean(a)) if a else np.inf
    best_off = min(offsets, key=_mae)
    consistency = {"frame_offset": best_off, "mae_by_offset": {str(o): round(_mae(o), 2) for o in offsets}}
    for k, v in diffs[best_off].items():
        a = np.abs(np.asarray(v))
        x, y = (np.asarray(z) for z in pairs[best_off][k])
        consistency[k] = {"frames": int(a.size), "mae_deg": round(float(a.mean()), 2),
                          "bias_deg": round(float(np.mean(v)), 2), "p90_abs_deg": round(float(np.percentile(a, 90)), 2),
                          "pearson_r": round(float(np.corrcoef(x, y)[0, 1]), 4) if a.size > 2 else None}

    discrim = {}
    for err in ("rounded_back", "knees_beyond_toes"):
        for desc in ("min_hip_angle", "min_knee_angle", "max_trunk_inclination", "max_knee_ahead_of_toe"):
            def vals(split, label, desc=desc):
                return [v[desc] for v in videos if v["split"] == split and v["label"] == label and v[desc] is not None]
            pos_c, neg_c = vals("train", err), vals("train", "correct")
            pos_t, neg_t = vals("test", err), vals("test", "correct")
            entry = {"auc_calibration": metrics.auc(pos_c, neg_c), "auc_test": metrics.auc(pos_t, neg_t),
                     "n_calibration": [len(pos_c), len(neg_c)], "n_test": [len(pos_t), len(neg_t)]}
            if pos_c and neg_c and pos_t and neg_t:
                thr, sgn = _youden(pos_c, neg_c)
                sens = float(np.mean([sgn * v >= sgn * thr for v in pos_t]))
                spec = float(np.mean([sgn * v < sgn * thr for v in neg_t]))
                entry["threshold_from_calibration"] = {"value": round(thr, 3), "error_if": ">=" if sgn > 0 else "<",
                                                       "test_sensitivity": round(sens, 3),
                                                       "test_specificity": round(spec, 3)}
            discrim[f"{err}:{desc}"] = entry

    report = {"dataset": "mydeadlift", "videos": len(videos),
              "angle_consistency_vs_authors": consistency if authors else "No se encontró el CSV de ángulos de los autores",
              "discrimination": discrim, "per_video": videos,
              "notes": ["La consistencia compara dos implementaciones sobre MediaPipe, no frente a una referencia "
                        "de captura de movimiento.",
                        ("El CSV numera los fotogramas desde 1 (en 8 videos desde 2): se prueban desfases -1..2 y se "
                         "informa el de menor error (frame_offset)."),
                        ("La espalda redondeada es curvatura de la columna: los puntos 2D de hombro y cadera no "
                         "la observan directamente. Una AUC alta puede deberse a variables asociadas (más "
                         "inclinación del tronco, otra posición de la cámara o del sujeto), no a medir la curvatura."),
                        ("AUC < 0,5 indica relación en sentido contrario. Con 2 sujetos de prueba y 8 combinaciones "
                         "evaluadas, ningún resultado basta para crear una regla.")]}
    write_report("biomechanics_mydeadlift", report)
    print(json.dumps(consistency, indent=1, ensure_ascii=False))


if __name__ == "__main__":
    main()
