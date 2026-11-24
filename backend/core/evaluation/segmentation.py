"""Segmentación del movimiento: fase instantánea y repeticiones completas.

Agrupa en un solo componente la derivada de la señal, la clasificación
excéntrica/concéntrica (``MotionDirection``) y el contador con histéresis
(``RepetitionCounter``). No conoce las reglas ni las variables del ejercicio:
recibe una señal escalar y su tiempo.

Limitación conocida (problema P1/P6 del informe de auditoría): la repetición
empieza y termina en los fotogramas que cruzan el umbral ``high`` del
contador. Las características de "posición inicial" y "posición final"
calculadas sobre esos fotogramas no representan el bloqueo real. La
segmentación por fases completas (posición inicial, descenso, punto crítico,
ascenso, posición final) se implementa en la etapa 8.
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


@dataclass
class SegmentationStep:
    phase: Phase
    completed: Repetition | None


class PhaseSegmenter:
    def __init__(self, config: SegmentationConfig) -> None:
        self.config = config
        self.counter = RepetitionCounter(config.high, config.low, config.rest_high, config.min_duration_s)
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
        return SegmentationStep(phase, completed)
