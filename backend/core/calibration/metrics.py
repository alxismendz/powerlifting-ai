"""Métricas de evaluación. Todas son estándar y se citan en el informe:

* PCK@α (Percentage of Correct Keypoints): un punto es correcto si su
  distancia a la anotación es ≤ α·max(ancho, alto) del cuadro de la persona.
  Es la métrica habitual de Penn Action (α = 0,2; Zhang et al., 2013).
* Error angular absoluto medio (MAE, grados) frente al ángulo calculado con
  los puntos anotados manualmente.
* Temblor (jitter): media de |segunda diferencia| de la posición,
  normalizada por el tamaño de la persona.
* Retraso (lag): desplazamiento en fotogramas que maximiza la correlación
  cruzada entre la velocidad filtrada y la de referencia.
* Conteo: error absoluto medio (MAE), error relativo (MAE normalizado, OBO =
  proporción de videos con error ≤ 1; métricas de RepCount, Hu et al., 2022).
* Repeticiones: emparejamiento uno a uno por IoU temporal ≥ 0,5 entre
  intervalos detectados y anotados -> precisión, exhaustividad y F1.
"""
from __future__ import annotations

import math
from collections.abc import Sequence

import numpy as np


def pck(pred: np.ndarray, gt: np.ndarray, visible: np.ndarray, scale: np.ndarray,
        alpha: float) -> tuple[int, int]:
    """(correctos, evaluados). ``pred``/``gt``: (N, J, 2) con NaN si falta;
    ``visible``: (N, J) bool; ``scale``: (N,). Un punto no detectado cuenta
    como incorrecto (no se descarta, para no inflar la métrica)."""
    d = np.linalg.norm(pred - gt, axis=-1)
    ok = (d <= alpha * scale[:, None]) & visible & ~np.isnan(d)
    return int(ok.sum()), int(visible.sum())


def angle_deg(a: np.ndarray, b: np.ndarray, c: np.ndarray) -> np.ndarray:
    """Ángulo ABC en grados para arrays (N, 2); NaN si falta algún punto."""
    v1, v2 = a - b, c - b
    ang = np.degrees(np.arctan2(v1[:, 1], v1[:, 0]) - np.arctan2(v2[:, 1], v2[:, 0]))
    ang = np.abs((ang + 180) % 360 - 180)
    return ang


def jitter(xy: np.ndarray, scale: float) -> float | None:
    """Media de |x[t+1] - 2x[t] + x[t-1]| / escala, para (N, 2)."""
    if len(xy) < 3:
        return None
    d2 = np.linalg.norm(xy[2:] - 2 * xy[1:-1] + xy[:-2], axis=-1)
    d2 = d2[~np.isnan(d2)]
    return float(d2.mean() / scale) if d2.size else None


def lag_frames(sig: np.ndarray, ref: np.ndarray, max_lag: int = 10) -> int | None:
    """Retraso de ``sig`` respecto de ``ref`` (positivo = ``sig`` llega tarde)."""
    a, b = np.diff(sig), np.diff(ref)
    m = ~(np.isnan(a) | np.isnan(b))
    if m.sum() < 2 * max_lag + 3:
        return None
    a, b = np.where(m, a, 0.0), np.where(m, b, 0.0)
    best, best_c = 0, -math.inf
    for k in range(-max_lag, max_lag + 1):
        x, y = (a[k:], b[:len(b) - k]) if k >= 0 else (a[:k], b[-k:])
        c = float(np.dot(x, y))
        if c > best_c:
            best, best_c = k, c
    return best


def count_errors(pred: Sequence[int], gt: Sequence[int]) -> dict[str, float]:
    p, g = np.asarray(pred, float), np.asarray(gt, float)
    err = np.abs(p - g)
    rel = err / np.maximum(g, 1)
    return {"videos": int(len(g)), "mae": float(err.mean()), "mae_normalized": float(rel.mean()),
            "obo": float((err <= 1).mean()), "exact": float((err == 0).mean())}


def interval_iou(a: tuple[float, float], b: tuple[float, float]) -> float:
    inter = max(0.0, min(a[1], b[1]) - max(a[0], b[0]))
    union = max(a[1], b[1]) - min(a[0], b[0])
    return inter / union if union > 0 else 0.0


def match_intervals(pred: Sequence[tuple[float, float]], gt: Sequence[tuple[float, float]],
                    min_iou: float = 0.5) -> tuple[int, int, int]:
    """(verdaderos positivos, falsos positivos, falsos negativos), voraz por IoU."""
    pairs = sorted(((interval_iou(p, g), i, j) for i, p in enumerate(pred) for j, g in enumerate(gt)),
                   reverse=True)
    used_p: set[int] = set()
    used_g: set[int] = set()
    for iou, i, j in pairs:
        if iou < min_iou:
            break
        if i not in used_p and j not in used_g:
            used_p.add(i)
            used_g.add(j)
    tp = len(used_p)
    return tp, len(pred) - tp, len(gt) - tp


def prf(tp: int, fp: int, fn: int) -> dict[str, float | None]:
    p = tp / (tp + fp) if tp + fp else None
    r = tp / (tp + fn) if tp + fn else None
    f = 2 * p * r / (p + r) if p and r else (0.0 if p is not None and r is not None else None)
    return {"tp": tp, "fp": fp, "fn": fn, "precision": p, "recall": r, "f1": f}


def auc(pos: Sequence[float], neg: Sequence[float]) -> float | None:
    """Área bajo la curva ROC (Mann-Whitney), sin dependencias externas."""
    pos = [v for v in pos if v is not None and not math.isnan(v)]
    neg = [v for v in neg if v is not None and not math.isnan(v)]
    if not pos or not neg:
        return None
    wins = sum((p > n) + 0.5 * (p == n) for p in pos for n in neg)
    return wins / (len(pos) * len(neg))
