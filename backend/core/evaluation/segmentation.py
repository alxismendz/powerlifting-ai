"""Segmentación del movimiento: fase instantánea y repeticiones completas.

Agrupa en un solo componente la derivada de la señal, la clasificación
excéntrica/concéntrica (``MotionDirection``) y el contador con histéresis
(``RepetitionCounter``). No conoce las reglas ni las variables del ejercicio:
recibe una señal escalar y su tiempo.

Fases de una repetición (etapa 6, corrige P1/E5):

* posición inicial: muestras de reposo de ``pre_window_s`` antes del inicio;
* fase excéntrica / concéntrica: signo de la velocidad (``MotionDirection``);
* punto crítico: instante del valor extremo (``turn_t``);
* posición final: muestras de ``post_window_s`` tras volver al reposo.

Las características de bloqueo se calculan sobre esas ventanas, no sobre el
fotograma que cruza el umbral.
"""
from __future__ import annotations

from dataclasses import dataclass

from core.biomechanics.kinematics import Differentiator
from core.biomechanics.phases import MotionDirection, Phase, Repetition, RepetitionCounter


@dataclass(frozen=True)
class SegmentationConfig:
    signal: str
    high: float | None
    low: float | None
    rest_high: bool = True
    min_duration_s: float = 0.0
    deadband_per_s: float = 5.0
    descending_is_eccentric: bool = True
    pre_window_s: float = 0.0
    post_window_s: float = 0.0
    arm_s: float = 0.0  # espera inicial (ver RepetitionCounter)
    start_in_rest: bool = False  # armar solo tras ver el reposo (ver RepetitionCounter)
    count_on_turn: bool = False  # contar al alcanzar el bloqueo (ver RepetitionCounter)


@dataclass
class SegmentationStep:
    phase: Phase
    completed: Repetition | None
    rep_state: str = "reposo"


class PhaseSegmenter:
    def __init__(self, config: SegmentationConfig) -> None:
        self.config = config
        self.counter = RepetitionCounter(
            config.high, config.low, config.rest_high, config.min_duration_s,
            config.pre_window_s, config.post_window_s, config.arm_s,
            config.start_in_rest, config.count_on_turn,
        )
        self.direction = MotionDirection(config.deadband_per_s, config.descending_is_eccentric)
        self._velocity = Differentiator()

    @property
    def enabled(self) -> bool:
        return self.counter.enabled

    @property
    def count(self) -> int:
        return self.counter.count

    def update(self, metrics: dict[str, float | None], t: float) -> SegmentationStep:
        signal = metrics.get(self.config.signal)
        phase = self.direction.classify(self._velocity(signal, t))
        completed = self.counter.update(signal, t, sample={"t": t, **metrics})
        return SegmentationStep(phase, completed, self.counter.state)

    def flush(self) -> Repetition | None:
        return self.counter.flush()
