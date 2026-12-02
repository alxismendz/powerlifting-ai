"""Evalúa MediaPipe (sin filtro y con el filtro actual) frente a Penn Action.

Mide, por ejercicio y por vista anotada: tasa de detección, PCK@0,1 y
PCK@0,2 (normalizado por el cuadro de la persona), error angular de rodilla,
cadera y codo frente a los ángulos calculados con los puntos anotados a mano,
temblor y tiempo medio de inferencia. No cambia el modelo: solo lo mide.

Uso::

    python scripts/calibration/evaluate_pose.py
"""
from __future__ import annotations

from collections import defaultdict

import numpy as np
from _common import write_report
from _penn import load_pairs

from core.calibration import metrics, penn_eval
from core.calibration.datasets import PENN_ACTIONS
from core.pipeline import SignalConfig


def _stats(v: list[float]) -> dict:
    a = np.asarray([x for x in v if not np.isnan(x)])
    if not a.size:
        return {"n": 0}
    return {"n": int(a.size), "mae": round(float(a.mean()), 2), "median": round(float(np.median(a)), 2),
            "p90": round(float(np.percentile(a, 90)), 2)}


def main() -> None:
    signal = SignalConfig()
    groups: dict[str, dict] = defaultdict(lambda: {
        "sequences": 0, "frames": 0, "detected": 0, "inference_ms": [],
        "pck": {k: [0, 0] for k in ("raw_0.1", "raw_0.2", "raw_flip_0.2", "filtered_0.2", "filtered_flip_0.2")},
        "angles": defaultdict(list), "jitter_raw": [], "jitter_filtered": [], "jitter_annotation": [],
        "flipped_frames": 0, "invalid_scale_frames": 0,
    })
    for seq, frames, meta in load_pairs():
        al = penn_eval.align(seq, len(frames))
        frames = frames[: al.n]
        raw = penn_eval.raw_array(frames)
        filt = penn_eval.smoothed_array(frames, signal)
        mask = penn_eval.flip_mask(raw, al.gt, al.visible)
        raw_f, filt_f = penn_eval.apply_flip(raw, mask), penn_eval.apply_flip(filt, mask)
        for key in (f"{PENN_ACTIONS[seq.action]}", f"{PENN_ACTIONS[seq.action]}/{seq.view or 'sin_vista'}", "total"):
            g = groups[key]
            g["sequences"] += 1
            g["frames"] += al.n
            g["detected"] += sum(fr.detected for fr in frames)
            g["flipped_frames"] += int(mask.sum())
            g["invalid_scale_frames"] += al.invalid_scale_frames
            if meta.get("mean_inference_ms") is not None:
                g["inference_ms"].append(meta["mean_inference_ms"])
            for name, p, alpha in (("raw_0.1", raw, .1), ("raw_0.2", raw, .2), ("raw_flip_0.2", raw_f, .2),
                                   ("filtered_0.2", filt, .2), ("filtered_flip_0.2", filt_f, .2)):
                ok, tot = metrics.pck(p, al.gt, al.visible, al.scale, alpha)
                g["pck"][name][0] += ok
                g["pck"][name][1] += tot
            for ang in penn_eval.ANGLES:
                for side in ("left", "right"):
                    ref = penn_eval.angle_series(al.gt, al.visible, ang, side)
                    for label, p in (("raw", raw_f), ("filtered", filt_f)):
                        err = np.abs(penn_eval.angle_series(p, None, ang, side) - ref)
                        g["angles"][f"{ang}_{label}"].extend(err[~np.isnan(ref)].tolist())
            if np.isnan(al.scale).all():
                continue
            s = float(np.nanmedian(al.scale))
            for j in range(raw.shape[1]):
                for lab, arr in (("jitter_raw", raw_f), ("jitter_filtered", filt_f), ("jitter_annotation", al.gt)):
                    v = metrics.jitter(arr[:, j], s)
                    if v is not None:
                        g[lab].append(v)

    report = {"dataset": "penn_action", "signal": vars(signal), "groups": {}}
    for key, g in sorted(groups.items()):
        report["groups"][key] = {
            "sequences": g["sequences"], "frames": g["frames"],
            "detection_rate": round(g["detected"] / g["frames"], 4) if g["frames"] else None,
            "excluded_zero_bbox_frames": g["invalid_scale_frames"],
            "lr_swapped_frames_rate": round(g["flipped_frames"] / g["frames"], 4) if g["frames"] else None,
            "mean_inference_ms": round(float(np.mean(g["inference_ms"])), 2) if g["inference_ms"] else None,
            "pck": {k: round(ok / tot, 4) if tot else None for k, (ok, tot) in g["pck"].items()},
            "angle_error_deg": {k: _stats(v) for k, v in sorted(g["angles"].items())},
            "jitter": {k: round(float(np.mean(g[k])), 5) if g[k] else None
                       for k in ("jitter_raw", "jitter_filtered", "jitter_annotation")},
        }
    report["notes"] = [
        "PCK: un punto no detectado cuenta como incorrecto.",
        "'flip': se intercambia izquierda/derecha por fotograma cuando reduce el error; Penn Action no documenta "
        "si 'left' es el lado de la persona o el de la imagen. Como el intercambio se elige con la referencia, "
        "el PCK 'flip' es una cota optimista; el PCK sin 'flip' es la cota pesimista.",
        "Los ángulos de referencia salen de puntos anotados a mano en 2D: miden la concordancia con el anotador, "
        "no el ángulo anatómico 3D.",
        "Los fotogramas con cuadro de persona de tamaño 0 se excluyen (excluded_zero_bbox_frames).",
        "La cabeza de Penn Action no se evalúa (no hay equivalente exacto en el esqueleto canónico).",
    ]
    write_report("pose_penn_action", report)
    t = report["groups"].get("total", {})
    print(f"Secuencias: {t.get('sequences')} | detección {t.get('detection_rate')} | PCK@0.2 {t.get('pck')}")


if __name__ == "__main__":
    main()
