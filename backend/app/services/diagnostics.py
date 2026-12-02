"""Diagnóstico técnico de una sesión de streaming.

Responde, con datos guardados en la base de datos, preguntas que antes solo
podían contestarse mirando la pantalla del teléfono:

* ¿Qué resolución y qué rotación llegan realmente desde la cámara?
* ¿Cuántos fotogramas por segundo recibe el servidor y dónde se va el tiempo
  (decodificación, modelo de pose, análisis)?
* ¿Qué articulaciones se ven de forma confiable y cuáles se interpolan?

No altera el procesamiento: solo observa. El resultado se añade al resumen de
la sesión (``summary["diagnostics"]``).
"""
from __future__ import annotations

import time
from collections import Counter
from dataclasses import dataclass, field
from typing import Any


@dataclass
class _Mean:
    total: float = 0.0
    n: int = 0

    def add(self, v: float) -> None:
        self.total += v
        self.n += 1

    @property
    def value(self) -> float | None:
        return round(self.total / self.n, 2) if self.n else None


@dataclass
class _JointStats:
    seen: int = 0          # fotogramas con el punto detectado (no interpolado)
    interpolated: int = 0  # fotogramas en los que se mantuvo el último valor
    confidence: _Mean = field(default_factory=_Mean)


class SessionDiagnostics:
    def __init__(self, clock=time.perf_counter) -> None:
        self._clock = clock
        self.frames = 0
        self.jpeg_bytes = _Mean()
        self.input_sizes: Counter[str] = Counter()
        self.processed_sizes: Counter[str] = Counter()
        self.rotations: Counter[int] = Counter()
        self.timing = {k: _Mean() for k in ("decode", "inference", "analysis", "total")}
        # Medidos en el teléfono (si el cliente los envía).
        self.phone_conversion_ms = _Mean()
        self.phone_rtt_ms = _Mean()
        self.phone_lost: int | None = None
        self.phone_stale: int | None = None
        self.frames_with_pose = 0
        self.joints: dict[str, _JointStats] = {}
        self._first_arrival: float | None = None
        self._last_arrival: float | None = None
        self._first_ts: int | None = None
        self._last_ts: int | None = None

    def record(
        self,
        *,
        jpeg_bytes: int,
        input_size: tuple[int, int],
        processed_size: tuple[int, int],
        rotation: int,
        ts_ms: int,
        detected: bool,
        points: dict[str, Any],
        timing_ms: dict[str, float],
        phone_conversion_ms: float | None = None,
        phone_rtt_ms: float | None = None,
        phone_lost: int | None = None,
        phone_stale: int | None = None,
    ) -> None:
        now = self._clock()
        if self._first_arrival is None:
            self._first_arrival, self._first_ts = now, ts_ms
        self._last_arrival, self._last_ts = now, ts_ms
        self.frames += 1
        self.jpeg_bytes.add(jpeg_bytes)
        self.input_sizes[f"{input_size[0]}x{input_size[1]}"] += 1
        self.processed_sizes[f"{processed_size[0]}x{processed_size[1]}"] += 1
        self.rotations[rotation] += 1
        for k, m in self.timing.items():
            if k in timing_ms:
                m.add(timing_ms[k])
        if phone_conversion_ms is not None:
            self.phone_conversion_ms.add(phone_conversion_ms)
        if phone_rtt_ms is not None:
            self.phone_rtt_ms.add(phone_rtt_ms)
        # Contadores acumulados: se guarda el último valor recibido.
        if phone_lost is not None:
            self.phone_lost = phone_lost
        if phone_stale is not None:
            self.phone_stale = phone_stale
        if detected:
            self.frames_with_pose += 1
        for name, p in points.items():
            js = self.joints.setdefault(name, _JointStats())
            if p.interpolated:
                js.interpolated += 1
            else:
                js.seen += 1
                js.confidence.add(p.confidence)

    def to_dict(self) -> dict[str, Any]:
        wall = (self._last_arrival - self._first_arrival) if self.frames > 1 else None
        phone = (self._last_ts - self._first_ts) / 1000 if self.frames > 1 else None
        n = self.frames or 1
        return {
            "frames": self.frames,
            "received_fps": round((self.frames - 1) / wall, 2) if wall else None,
            "phone_span_s": round(phone, 2) if phone is not None else None,
            "server_span_s": round(wall, 2) if wall is not None else None,
            "jpeg_kb_mean": round(self.jpeg_bytes.value / 1024, 1) if self.jpeg_bytes.value else None,
            "input_sizes": dict(self.input_sizes),
            "processed_sizes": dict(self.processed_sizes),
            "rotations": {str(k): v for k, v in self.rotations.items()},
            "timing_ms_mean": {k: m.value for k, m in self.timing.items()},
            "phone_jpeg_conversion_ms_mean": self.phone_conversion_ms.value,
            "phone_round_trip_ms_mean": self.phone_rtt_ms.value,
            "phone_lost_frames": self.phone_lost,
            "phone_stale_dropped_frames": self.phone_stale,
            "pose_rate": round(self.frames_with_pose / n, 3),
            # Fracción de fotogramas en que cada punto se vio (no interpolado)
            # y su confianza media cuando se vio.
            "joints": {
                name: {
                    "seen_rate": round(js.seen / n, 3),
                    "interpolated_rate": round(js.interpolated / n, 3),
                    "confidence_mean": js.confidence.value,
                }
                for name, js in sorted(self.joints.items())
            },
        }
