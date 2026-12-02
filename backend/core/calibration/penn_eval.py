"""Comparación de puntos del sistema con las anotaciones manuales de Penn Action."""
from __future__ import annotations

from dataclasses import dataclass

import numpy as np

from core.calibration import metrics
from core.calibration.cache import RawFrame, smooth
from core.calibration.datasets import JOINTS_EVAL, PennSequence
from core.pipeline import SignalConfig

_IDX = {j: i for i, j in enumerate(JOINTS_EVAL)}
_SWAP = [_IDX[j.replace("left_", "TMP_").replace("right_", "left_").replace("TMP_", "right_")] for j in JOINTS_EVAL]

ANGLES = {  # (a, b, c): ángulo en b
    "knee": ("hip", "knee", "ankle"),
    "hip": ("shoulder", "hip", "knee"),
    "elbow": ("shoulder", "elbow", "wrist"),
}


def raw_array(frames: list[RawFrame], min_conf: float = 0.0) -> np.ndarray:
    out = np.full((len(frames), len(JOINTS_EVAL), 2), np.nan)
    for i, fr in enumerate(frames):
        for j, (x, y, c) in fr.to_pixels().items():
            if j in _IDX and c >= min_conf:
                out[i, _IDX[j]] = (x, y)
    return out


def smoothed_array(frames: list[RawFrame], signal: SignalConfig) -> np.ndarray:
    out = np.full((len(frames), len(JOINTS_EVAL), 2), np.nan)
    for i, pts in enumerate(smooth(frames, signal)):
        for j, p in pts.items():
            if j in _IDX:
                out[i, _IDX[j]] = (p.x, p.y)
    return out


@dataclass
class Aligned:
    gt: np.ndarray
    visible: np.ndarray
    scale: np.ndarray
    n: int
    invalid_scale_frames: int = 0


def align(seq: PennSequence, n_frames: int) -> Aligned:
    """Recorta a la longitud común. Los fotogramas cuyo cuadro de persona
    tiene tamaño 0 (existen en Penn Action, p. ej. 0374 y 1825) no permiten
    normalizar: se excluyen de toda métrica y se cuentan aparte."""
    n = min(n_frames, seq.xy.shape[0])
    scale = seq.scale[:n].astype(float)
    bad = ~(scale > 0)
    scale = np.where(bad, np.nan, scale)
    visible = seq.visible[:n] & ~bad[:, None]
    return Aligned(seq.xy[:n], visible, scale, n, int(bad.sum()))


def flip_mask(pred: np.ndarray, gt: np.ndarray, visible: np.ndarray) -> np.ndarray:
    """True en los fotogramas donde intercambiar izquierda/derecha acerca la
    predicción a la anotación. Penn Action no documenta si 'left' es el lado
    de la persona o el de la imagen, así que se informa con y sin intercambio."""
    def cost(p):
        d = np.linalg.norm(p - gt, axis=-1)
        return np.nansum(np.where(visible, d, 0.0), axis=1)
    return cost(pred[:, _SWAP]) < cost(pred)


def apply_flip(pred: np.ndarray, mask: np.ndarray) -> np.ndarray:
    out = pred.copy()
    out[mask] = pred[mask][:, _SWAP]
    return out


def angle_series(xy: np.ndarray, visible: np.ndarray | None, name: str, side: str) -> np.ndarray:
    a, b, c = (xy[:, _IDX[f"{side}_{j}"]] for j in ANGLES[name])
    ang = metrics.angle_deg(a, b, c)
    if visible is not None:
        ok = visible[:, _IDX[f"{side}_{ANGLES[name][0]}"]] & visible[:, _IDX[f"{side}_{ANGLES[name][1]}"]] \
            & visible[:, _IDX[f"{side}_{ANGLES[name][2]}"]]
        ang = np.where(ok, ang, np.nan)
    return ang


def position_error(pred: np.ndarray, al: Aligned) -> np.ndarray:
    """Distancia normalizada por el tamaño de la persona en puntos visibles."""
    d = np.linalg.norm(pred - al.gt, axis=-1) / al.scale[:, None]
    return np.where(al.visible, d, np.nan)
