"""Contratos de los componentes propios de cada ejercicio.

* ``MetricsExtractor``: variables cinemáticas de un fotograma a partir de los
  puntos ya filtrados (nombres del esqueleto canónico, nunca índices de un
  modelo de pose concreto).
* ``FeatureExtractor``: características de una repetición completa, que son
  la entrada del motor de reglas.
"""
from __future__ import annotations

from abc import ABC, abstractmethod
from collections.abc import Callable, Mapping
from typing import Any

from core.biomechanics.phases import Repetition

#: Rango de frecuencia (fotogramas por segundo) en el que se calibraron los
#: umbrales de "sin descenso" (app en vivo: ~4,5-9 FPS). La medida depende de
#: los FPS (más ruido entre fotogramas a más FPS; comprobado con Penn Action a
#: 30 y a 7,5 FPS, docs/16), así que fuera de este rango no se evalúa.
REVERSAL_FPS_RANGE = (3.0, 12.0)


class MetricsExtractor(ABC):
    #: articulaciones (sin prefijo de lado) que deben verse para analizar
    required_joints: tuple[str, ...] = ()

    @abstractmethod
    def compute(self, points: dict, t: float) -> dict[str, float | None]:
        """Variables cinemáticas del fotograma actual."""


class FeatureExtractor(ABC):
    def __init__(self, params: Mapping[str, Any] | None = None) -> None:
        self.params = dict(params or {})

    @abstractmethod
    def extract(self, rep: Repetition) -> dict[str, float | None]:
        """Características de una repetición completa."""

    # Utilidades comunes ----------------------------------------------------
    @staticmethod
    def sample_at(rep: Repetition, t: float) -> dict:
        if not rep.samples:
            return {}
        return min(rep.samples, key=lambda s: abs(s["t"] - t))

    @staticmethod
    def extreme(rep: Repetition, key: str, fn: Callable = max) -> float | None:
        return FeatureExtractor.extreme_in(rep.samples, key, fn)

    @staticmethod
    def extreme_in(samples: list[dict], key: str, fn: Callable = max) -> float | None:
        vals = [s[key] for s in samples if s.get(key) is not None]
        return fn(vals) if vals else None

    @staticmethod
    def samples_fps(samples: list[dict]) -> float | None:
        """Fotogramas por segundo de un tramo (por sus instantes ``t``)."""
        ts = sorted(s["t"] for s in samples)
        if len(ts) < 2 or ts[-1] <= ts[0]:
            return None
        return (len(ts) - 1) / (ts[-1] - ts[0])

    @staticmethod
    def reversal(samples: list[dict], key: str,
                 fps_range: tuple[float, float] = REVERSAL_FPS_RANGE) -> float | None:
        """Mayor retroceso hacia abajo (``y`` crece hacia abajo) de una
        trayectoria que debería subir: ``max(y - mínimo previo)``.

        ``None`` (regla "no evaluable") si hay menos de 2 muestras o si el tramo
        se capturó fuera de ``fps_range``, donde el umbral no está calibrado."""
        vals = [s for s in samples if s.get(key) is not None]
        if len(vals) < 2:
            return None
        fps = FeatureExtractor.samples_fps(vals)
        if fps is None or not fps_range[0] <= fps <= fps_range[1]:
            return None
        best, rev = vals[0][key], 0.0
        for s in vals[1:]:
            y = s[key]
            rev, best = max(rev, y - best), min(best, y)
        return rev
