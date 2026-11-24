"""Filtrado y estabilización temporal de puntos clave.

Se usa el filtro One Euro (Casiez, Roussel y Vogel, CHI 2012): un paso bajo
cuya frecuencia de corte aumenta con la velocidad. En reposo suaviza mucho
(elimina el temblor de los puntos) y en movimientos rápidos suaviza poco
(evita retraso). Es adecuado para tiempo real porque es causal: no necesita
fotogramas futuros, a diferencia de un Butterworth de fase cero.
"""
from __future__ import annotations

import math
from dataclasses import dataclass


def _alpha(cutoff_hz: float, dt: float) -> float:
    tau = 1.0 / (2 * math.pi * cutoff_hz)
    return 1.0 / (1.0 + tau / dt)


class OneEuroFilter:
    def __init__(self, min_cutoff: float = 1.0, beta: float = 0.05, d_cutoff: float = 1.0):
        self.min_cutoff = min_cutoff
        self.beta = beta
        self.d_cutoff = d_cutoff
        self._x: float | None = None
        self._dx = 0.0
        self._t: float | None = None

    def reset(self) -> None:
        self._x, self._dx, self._t = None, 0.0, None

    def __call__(self, x: float, t: float) -> float:
        if self._x is None or self._t is None or t <= self._t:
            self._x, self._t = x, t
            return x
        dt = t - self._t
        dx = (x - self._x) / dt
        a_d = _alpha(self.d_cutoff, dt)
        self._dx = a_d * dx + (1 - a_d) * self._dx
        cutoff = self.min_cutoff + self.beta * abs(self._dx)
        a = _alpha(cutoff, dt)
        self._x = a * x + (1 - a) * self._x
        self._t = t
        return self._x


@dataclass
class SmoothedPoint:
    x: float
    y: float
    confidence: float
    interpolated: bool = False


class LandmarkSmoother:
    """Aplica control de confianza + retención breve + One Euro por punto.

    * Puntos con confianza < ``min_confidence`` se descartan.
    * Si un punto desaparece, se mantiene su último valor durante
      ``max_hold_frames`` fotogramas (marcado como interpolado); después se
      considera ausente.
    """

    def __init__(
        self,
        min_confidence: float = 0.5,
        max_hold_frames: int = 3,
        min_cutoff: float = 1.0,
        beta: float = 0.05,
    ) -> None:
        self.min_confidence = min_confidence
        self.max_hold_frames = max_hold_frames
        self.min_cutoff = min_cutoff
        self.beta = beta
        self._filters: dict[str, tuple[OneEuroFilter, OneEuroFilter]] = {}
        self._last: dict[str, SmoothedPoint] = {}
        self._missing: dict[str, int] = {}

    def reset(self) -> None:
        self._filters.clear()
        self._last.clear()
        self._missing.clear()

    def update(
        self, points_px: dict[str, tuple[float, float, float]], t: float
    ) -> dict[str, SmoothedPoint]:
        out: dict[str, SmoothedPoint] = {}
        names = set(points_px) | set(self._last)
        for name in names:
            p = points_px.get(name)
            if p is not None and p[2] >= self.min_confidence:
                fx, fy = self._filters.setdefault(
                    name,
                    (OneEuroFilter(self.min_cutoff, self.beta), OneEuroFilter(self.min_cutoff, self.beta)),
                )
                sp = SmoothedPoint(fx(p[0], t), fy(p[1], t), p[2])
                self._last[name] = sp
                self._missing[name] = 0
                out[name] = sp
            elif name in self._last:
                miss = self._missing.get(name, 0) + 1
                self._missing[name] = miss
                if miss <= self.max_hold_frames:
                    last = self._last[name]
                    out[name] = SmoothedPoint(last.x, last.y, last.confidence, interpolated=True)
                else:
                    self._last.pop(name, None)
                    self._filters.pop(name, None)
        return out
