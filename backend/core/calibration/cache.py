"""Caché de puntos clave crudos (salida del modelo, antes del filtro).

Formato ``raw_landmarks.jsonl``: una línea por fotograma::

    {"frame": 0, "t": 0.0, "detected": true, "image": {"w": 640, "h": 480},
     "landmarks": {"left_knee": [x, y, confianza], ...}}

``x`` e ``y`` están normalizados a [0, 1] respecto de la imagen ya rotada,
igual que ``PoseResult``. Junto al archivo se escribe ``meta.json`` con la
fuente, el modelo y la fecha de extracción.
"""
from __future__ import annotations

import json
from collections.abc import Iterable, Iterator
from dataclasses import dataclass
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

import numpy as np

from core.biomechanics.filters import LandmarkSmoother, SmoothedPoint
from core.exercises.base import ExerciseAnalyzer, FrameAnalysis
from core.pipeline import SignalConfig
from core.pose.base import PoseEstimator


@dataclass
class RawFrame:
    frame: int
    t: float
    detected: bool
    w: int
    h: int
    landmarks: dict[str, tuple[float, float, float]]  # normalizados

    def to_pixels(self) -> dict[str, tuple[float, float, float]]:
        return {n: (x * self.w, y * self.h, c) for n, (x, y, c) in self.landmarks.items()}

    def to_json(self) -> dict[str, Any]:
        return {
            "frame": self.frame, "t": round(self.t, 4), "detected": self.detected,
            "image": {"w": self.w, "h": self.h},
            "landmarks": {n: [round(x, 5), round(y, 5), round(c, 4)] for n, (x, y, c) in self.landmarks.items()},
        }

    @classmethod
    def from_json(cls, d: dict[str, Any]) -> RawFrame:
        return cls(int(d["frame"]), float(d["t"]), bool(d["detected"]), int(d["image"]["w"]),
                   int(d["image"]["h"]), {n: (v[0], v[1], v[2]) for n, v in d.get("landmarks", {}).items()})


def extract(frames: Iterable[tuple[int, int, np.ndarray]], estimator: PoseEstimator) -> Iterator[RawFrame]:
    """``frames``: (índice, marca de tiempo ms, imagen RGB)."""
    for i, ts, rgb in frames:
        r = estimator.estimate(rgb, ts)
        lms = {n: (lm.x, lm.y, lm.confidence) for n, lm in r.landmarks.items()} if r.detected else {}
        yield RawFrame(i, ts / 1000, r.detected, r.image_width, r.image_height, lms)


def write_cache(out_dir: Path, frames: Iterable[RawFrame], meta: dict[str, Any]) -> int:
    out_dir.mkdir(parents=True, exist_ok=True)
    n = 0
    tmp = out_dir / "raw_landmarks.jsonl.part"
    with tmp.open("w", encoding="utf-8") as f:
        for fr in frames:
            f.write(json.dumps(fr.to_json(), separators=(",", ":")) + "\n")
            n += 1
    tmp.replace(out_dir / "raw_landmarks.jsonl")
    meta = {**meta, "frames": n, "extracted_at": datetime.now(timezone.utc).isoformat(timespec="seconds")}
    (out_dir / "meta.json").write_text(json.dumps(meta, indent=2, ensure_ascii=False), encoding="utf-8")
    return n


def read_cache(path: Path) -> list[RawFrame]:
    if path.is_dir():
        path = path / "raw_landmarks.jsonl"
    with path.open(encoding="utf-8") as f:
        return [RawFrame.from_json(json.loads(line)) for line in f if line.strip()]


def smooth(frames: list[RawFrame], signal: SignalConfig) -> list[dict[str, SmoothedPoint]]:
    """Aplica el mismo control de confianza + One Euro del sistema."""
    sm = LandmarkSmoother(signal.keypoint_min_confidence, signal.keypoint_max_hold_frames,
                          signal.one_euro_min_cutoff, signal.one_euro_beta)
    return [sm.update(fr.to_pixels() if fr.detected else {}, fr.t) for fr in frames]


def replay(frames: list[RawFrame], analyzer: ExerciseAnalyzer,
           signal: SignalConfig | None = None) -> list[FrameAnalysis]:
    """Reproduce la cadena completa (filtro + ejercicio) sobre la caché."""
    pts = smooth(frames, signal or SignalConfig())
    out = [analyzer.process(p, fr.t) for p, fr in zip(pts, frames, strict=True)]
    analyzer.flush()
    return out
