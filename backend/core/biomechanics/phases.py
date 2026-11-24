"""Detección de fases del movimiento y conteo de repeticiones.

* ``MotionDirection``: clasifica cada instante como excéntrico, concéntrico o
  estable según el signo de la velocidad de la señal (con una banda muerta
  para no reaccionar al ruido).
* ``RepetitionCounter``: máquina de estados con histéresis (dos umbrales).

Los umbrales NO están fijados en el código: se leen de la configuración de
cada ejercicio (``exercises/*/config.yaml``). Mientras sean ``null`` el conteo
queda desactivado; deben calibrarse experimentalmente (Capítulo III).
"""
from __future__ import annotations

from dataclasses import dataclass, field
from enum import Enum


class Phase(str, Enum):
    UNKNOWN = "desconocida"
    STABLE = "estable"
    ECCENTRIC = "excentrica"
    CONCENTRIC = "concentrica"


class MotionDirection:
    """``descending_is_eccentric``: True si al bajar la señal el músculo trabaja
    en excéntrico (p. ej., ángulo de rodilla en sentadilla)."""

    def __init__(self, deadband_per_s: float, descending_is_eccentric: bool = True) -> None:
        self.deadband = deadband_per_s
        self.descending_is_eccentric = descending_is_eccentric

    def classify(self, velocity: float | None) -> Phase:
        if velocity is None:
            return Phase.UNKNOWN
        if abs(velocity) <= self.deadband:
            return Phase.STABLE
        descending = velocity < 0
        if descending == self.descending_is_eccentric:
            return Phase.ECCENTRIC
        return Phase.CONCENTRIC


@dataclass
class Repetition:
    index: int
    start_t: float
    turn_t: float
    end_t: float
    extreme_value: float
    samples: list[dict] = field(default_factory=list)

    @property
    def duration_s(self) -> float:
        return self.end_t - self.start_t


class RepetitionCounter:
    """Cuenta repeticiones sobre una señal escalar con histéresis.

    ``rest_high=True`` (sentadilla, press): en reposo la señal es alta; una
    repetición = bajar de ``high`` -> cruzar ``low`` -> volver sobre ``high``.
    ``rest_high=False`` (peso muerto desde el suelo): en reposo la señal es
    baja; una repetición = superar ``low`` -> alcanzar ``high`` (bloqueo) ->
    volver por debajo de ``low``.
    """

    def __init__(
        self,
        high: float | None,
        low: float | None,
        rest_high: bool = True,
        min_duration_s: float = 0.0,
    ) -> None:
        self.high = high
        self.low = low
        self.rest_high = rest_high
        self.min_duration_s = min_duration_s
        self.count = 0
        self.reps: list[Repetition] = []
        self._state = "rest"
        self._start_t = 0.0
        self._turn_t = 0.0
        self._extreme = 0.0
        self._samples: list[dict] = []

    @property
    def enabled(self) -> bool:
        return self.high is not None and self.low is not None and self.high > self.low

    @property
    def state(self) -> str:
        return self._state

    def _away(self, v: float) -> bool:  # salió de la zona de reposo
        return v < self.high if self.rest_high else v > self.low  # type: ignore[operator]

    def _deep(self, v: float) -> bool:  # alcanzó la zona de inversión
        return v <= self.low if self.rest_high else v >= self.high  # type: ignore[operator]

    def _back(self, v: float) -> bool:  # volvió a la zona de reposo
        return v >= self.high if self.rest_high else v <= self.low  # type: ignore[operator]

    def _more_extreme(self, v: float) -> bool:
        return v < self._extreme if self.rest_high else v > self._extreme

    def update(self, value: float | None, t: float, sample: dict | None = None) -> Repetition | None:
        """Procesa una muestra; devuelve la repetición si acaba de completarse."""
        if not self.enabled or value is None:
            return None
        if self._state == "rest":
            if self._away(value):
                self._state, self._start_t, self._extreme = "moving", t, value
                self._samples = []
        if self._state in ("moving", "turned"):
            if sample is not None:
                self._samples.append(sample)
            if self._more_extreme(value):
                self._extreme, self._turn_t = value, t
            if self._state == "moving" and self._deep(value):
                self._state = "turned"
            elif self._state == "moving" and self._back(value):
                self._state = "rest"  # movimiento parcial: no cuenta
            elif self._state == "turned" and self._back(value):
                self._state = "rest"
                if t - self._start_t >= self.min_duration_s:
                    self.count += 1
                    rep = Repetition(
                        self.count, self._start_t, self._turn_t, t, self._extreme, self._samples
                    )
                    self.reps.append(rep)
                    return rep
        return None
