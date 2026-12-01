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
