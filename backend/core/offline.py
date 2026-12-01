"""Análisis fuera de línea (etapa 6).

Aplica exactamente la misma cadena que el streaming en vivo
(``core.pipeline.FramePipeline`` + módulo del ejercicio) a:

* un archivo de video grabado (``analyze_video``), o
* los puntos clave grabados de una sesión real del teléfono
  (``replay_landmarks``, archivo ``datasets/raw/<sesión>/landmarks.jsonl``).

Sirve para calibrar los umbrales del contador y de las reglas, y para la
validación experimental frente al criterio de referencia (juez o
entrenador), sin depender de la red ni del teléfono. No usa FastAPI ni la
base de datos.
"""
from __future__ import annotations

import csv
import json
from collections.abc import Iterator
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any

from core.biomechanics.filters import SmoothedPoint
from core.exercises.base import ExerciseAnalyzer, FrameAnalysis
from core.pipeline import FramePipeline


@dataclass
class OfflineResult:
    rows: list[dict[str, Any]] = field(default_factory=list)
    summary: dict[str, Any] = field(default_factory=dict)

    def write(self, out_dir: Path) -> dict[str, Path]:
        out_dir.mkdir(parents=True, exist_ok=True)
        paths = {"frames": out_dir / "frames.csv", "summary": out_dir / "summary.json"}
        keys: list[str] = []
        for r in self.rows:
            keys.extend(k for k in r if k not in keys)
        with paths["frames"].open("w", newline="", encoding="utf-8") as f:
            w = csv.DictWriter(f, fieldnames=keys)
            w.writeheader()
            w.writerows(self.rows)
        paths["summary"].write_text(json.dumps(self.summary, indent=2, ensure_ascii=False), encoding="utf-8")
        return paths


def _row(frame: int, t: float, detected: bool, analysis: FrameAnalysis) -> dict[str, Any]:
    row: dict[str, Any] = {
        "frame": frame, "t_s": round(t, 4), "detected": int(detected),
        "phase": analysis.phase.value, "rep_state": analysis.rep_state, "reps": analysis.reps,
    }
    for k, v in analysis.metrics.items():
        row[k] = None if v is None else round(v, 4)
    return row


def _finish(analyzer: ExerciseAnalyzer, rows: list[dict[str, Any]], extra: dict[str, Any]) -> OfflineResult:
    analyzer.flush()
    summary = analyzer.summary()
    summary.update(extra)
    return OfflineResult(rows, summary)


def iter_video(path: Path, rotation: int = 0, max_side: int = 960) -> Iterator[tuple[int, int, Any]]:
    """(índice, marca de tiempo en ms, imagen RGB) de cada fotograma del video."""
    import cv2

    from core.vision.frame_decoder import prepare_frame

    cap = cv2.VideoCapture(str(path))
    if not cap.isOpened():
        raise FileNotFoundError(f"No se pudo abrir el video: {path}")
    fps = cap.get(cv2.CAP_PROP_FPS) or 30.0
    i, last_ts = 0, -1
    try:
        while True:
            ok, bgr = cap.read()
            if not ok:
                break
            ts = int(round(cap.get(cv2.CAP_PROP_POS_MSEC)))
            if ts <= last_ts:  # algunos contenedores no informan la posición
                ts = int(round(i * 1000 / fps))
            last_ts = ts
            yield i, ts, prepare_frame(bgr, rotation, False, max_side)
            i += 1
    finally:
        cap.release()


def analyze_video(
    path: Path,
    pipeline: FramePipeline,
    rotation: int = 0,
    max_side: int = 960,
    on_frame=None,
) -> OfflineResult:
    """``on_frame(rgb, FrameResult)`` opcional (p. ej., para escribir un video anotado)."""
    rows: list[dict[str, Any]] = []
    pose_ms = 0.0
    n = 0
    for i, ts, rgb in iter_video(path, rotation, max_side):
        r = pipeline.process(rgb, ts)
        rows.append(_row(i, ts / 1000, r.pose.detected, r.analysis))
        pose_ms += r.pose_ms
        n += 1
        if on_frame is not None:
            on_frame(rgb, r)
    if n == 0:
        raise ValueError(f"El video no tiene fotogramas legibles: {path}")
    info = pipeline.estimator.info
    return _finish(pipeline.analyzer, rows, {
        "source": {"type": "video", "path": str(path), "frames": n, "rotation": rotation,
                   "duration_s": rows[-1]["t_s"]},
        "model": {"backend": info.backend, "name": info.name, "version": info.version},
        "mean_inference_ms": round(pose_ms / n, 2),
    })


def replay_landmarks(path: Path, analyzer: ExerciseAnalyzer) -> OfflineResult:
    """Vuelve a analizar los puntos clave grabados de una sesión del teléfono.

    Cada línea del archivo es ``{"seq", "t", "detected", "landmarks", "image"}``
    con los puntos ya filtrados en coordenadas normalizadas. Se reconstruyen
    los píxeles con el tamaño de imagen grabado (necesario para los ángulos)
    y se pasan directamente al módulo del ejercicio: así se prueban otros
    umbrales sin repetir la sesión.
    """
    rows: list[dict[str, Any]] = []
    n = 0
    with path.open(encoding="utf-8") as f:
        for line in f:
            if not line.strip():
                continue
            rec = json.loads(line)
            img = rec.get("image")
            if not img:
                raise ValueError(
                    "El archivo no tiene el tamaño de imagen ('image'); se grabó con una versión "
                    "anterior a la etapa 6 y no permite reconstruir los ángulos."
                )
            w, h = img["w"], img["h"]
            points = {
                name: SmoothedPoint(v[0] * w, v[1] * h, v[2], bool(v[3]) if len(v) > 3 else False)
                for name, v in rec.get("landmarks", {}).items()
            }
            a = analyzer.process(points, float(rec["t"]))
            rows.append(_row(int(rec.get("seq", n)), float(rec["t"]), bool(rec.get("detected")), a))
            n += 1
    if n == 0:
        raise ValueError(f"Archivo de puntos clave vacío: {path}")
    return _finish(analyzer, rows, {"source": {"type": "landmarks", "path": str(path), "frames": n}})
