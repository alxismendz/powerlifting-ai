"""Marco común de los módulos de evaluación de ejercicios.

Separación de responsabilidades:

* El **analizador** de cada ejercicio (``analyzer.py``) solo calcula variables
  cinemáticas por fotograma y características por repetición.
* Las **reglas** se declaran en ``config.yaml`` (variable, comparador, umbral
  y fuente normativa/bibliográfica). Así, los criterios técnicos pueden
  incorporarse y validarse progresivamente sin tocar el código.

Un umbral ``null`` significa "pendiente de definir": la regla devuelve
``no_configurado`` en lugar de inventar un criterio.
"""
from __future__ import annotations

import operator
from abc import ABC, abstractmethod
from dataclasses import dataclass, field
from enum import Enum
from pathlib import Path
from typing import Any

import yaml

from app.biomechanics.kinematics import Differentiator
from app.biomechanics.phases import MotionDirection, Phase, Repetition, RepetitionCounter

_COMPARATORS = {">=": operator.ge, "<=": operator.le, ">": operator.gt, "<": operator.lt}


class RuleStatus(str, Enum):
    PASS = "cumple"
    FAIL = "no_cumple"
    NOT_EVALUABLE = "no_evaluable"
    NOT_CONFIGURED = "no_configurado"


@dataclass
class RuleResult:
    rule_id: str
    description: str
    status: RuleStatus
    value: float | None
    threshold: float | None
    source: str
    message: str

    def to_dict(self) -> dict[str, Any]:
        return {
            "rule_id": self.rule_id,
            "description": self.description,
            "status": self.status.value,
            "value": self.value,
            "threshold": self.threshold,
            "source": self.source,
            "message": self.message,
        }


@dataclass
class RuleSpec:
    id: str
    description: str
    feature: str
    comparator: str
    threshold: float | None
    source: str = ""
    feedback_fail: str = ""
    feedback_pass: str = ""

    def evaluate(self, features: dict[str, float | None]) -> RuleResult:
        value = features.get(self.feature)
        if self.threshold is None:
            return RuleResult(self.id, self.description, RuleStatus.NOT_CONFIGURED, value, None,
                              self.source, "Criterio pendiente de definir y validar")
        if value is None:
            return RuleResult(self.id, self.description, RuleStatus.NOT_EVALUABLE, None,
                              self.threshold, self.source,
                              "No evaluable: puntos clave insuficientes o no visibles")
        ok = _COMPARATORS[self.comparator](value, self.threshold)
        return RuleResult(
            self.id, self.description, RuleStatus.PASS if ok else RuleStatus.FAIL, value,
            self.threshold, self.source, self.feedback_pass if ok else self.feedback_fail,
        )


@dataclass
class ExerciseConfig:
    id: str
    name: str
    recommended_view: str
    signal: str
    high: float | None
    low: float | None
    rest_high: bool
    min_duration_s: float
    deadband_per_s: float
    descending_is_eccentric: bool
    rules: list[RuleSpec]
    params: dict[str, Any] = field(default_factory=dict)

    @classmethod
    def load(cls, path: Path) -> ExerciseConfig:
        raw = yaml.safe_load(path.read_text(encoding="utf-8"))
        c, d = raw["counter"], raw["direction"]
        rules = []
        for r in raw.get("rules", []):
            if r["comparator"] not in _COMPARATORS:
                raise ValueError(f"Comparador inválido en {path}: {r['comparator']}")
            rules.append(RuleSpec(**r))
        return cls(
            id=raw["id"], name=raw["name"], recommended_view=raw.get("recommended_view", ""),
            signal=c["signal"], high=c.get("high"), low=c.get("low"),
            rest_high=bool(c.get("rest_high", True)),
            min_duration_s=float(c.get("min_duration_s", 0.0)),
            deadband_per_s=float(d.get("deadband_per_s", 5.0)),
            descending_is_eccentric=bool(d.get("descending_is_eccentric", True)),
            rules=rules, params=raw.get("params", {}) or {},
        )


@dataclass
class FrameAnalysis:
    metrics: dict[str, float | None]
    phase: Phase
    reps: int
    counter_enabled: bool
    feedback: list[str] = field(default_factory=list)
    completed_rep: dict[str, Any] | None = None


class ExerciseAnalyzer(ABC):
    """Base de los módulos de sentadilla, press de banca y peso muerto."""

    #: articulaciones que deben verse para analizar el ejercicio
    required_joints: tuple[str, ...] = ()

    def __init__(self, config: ExerciseConfig) -> None:
        self.config = config
        self.counter = RepetitionCounter(config.high, config.low, config.rest_high, config.min_duration_s)
        self.direction = MotionDirection(config.deadband_per_s, config.descending_is_eccentric)
        self._signal_velocity = Differentiator()
        self.rep_results: list[dict[str, Any]] = []
        self.frames = 0
        self.frames_with_pose = 0

    @property
    def exercise_id(self) -> str:
        return self.config.id

    @abstractmethod
    def compute_metrics(self, points: dict, t: float) -> dict[str, float | None]:
        """Variables cinemáticas del fotograma actual."""

    @abstractmethod
    def rep_features(self, rep: Repetition) -> dict[str, float | None]:
        """Características de una repetición completa (entrada de las reglas)."""

    def process(self, points: dict, t: float) -> FrameAnalysis:
        self.frames += 1
        if points:
            self.frames_with_pose += 1
        metrics = self.compute_metrics(points, t) if points else {}
        signal = metrics.get(self.config.signal)
        velocity = self._signal_velocity(signal, t)
        phase = self.direction.classify(velocity)
        feedback: list[str] = []
        missing = [j for j in self.required_joints if not self._joint_visible(points, j)]
        if missing:
            feedback.append("No se ven bien: " + ", ".join(missing))

        rep = self.counter.update(signal, t, sample={"t": t, **metrics})
        completed = None
        if rep is not None:
            features = self.rep_features(rep)
            features["duration_s"] = rep.duration_s
            results = [r.evaluate(features) for r in self.config.rules]
            completed = {
                "index": rep.index,
                "start_t": rep.start_t,
                "end_t": rep.end_t,
                "features": features,
                "rules": [r.to_dict() for r in results],
            }
            self.rep_results.append(completed)
            feedback.extend(r.message for r in results if r.status == RuleStatus.FAIL and r.message)
        return FrameAnalysis(metrics, phase, self.counter.count, self.counter.enabled, feedback, completed)

    @staticmethod
    def _joint_visible(points: dict, joint: str) -> bool:
        return f"left_{joint}" in points or f"right_{joint}" in points or joint in points

    def summary(self) -> dict[str, Any]:
        statuses: dict[str, dict[str, int]] = {}
        for rep in self.rep_results:
            for r in rep["rules"]:
                s = statuses.setdefault(r["rule_id"], {})
                s[r["status"]] = s.get(r["status"], 0) + 1
        return {
            "exercise": self.config.id,
            "repetitions": self.counter.count,
            "counter_enabled": self.counter.enabled,
            "frames": self.frames,
            "frames_with_pose": self.frames_with_pose,
            "detection_rate": (self.frames_with_pose / self.frames) if self.frames else 0.0,
            "rules_summary": statuses,
            "reps": self.rep_results,
        }

    # Utilidad para las subclases --------------------------------------------
    @staticmethod
    def sample_at(rep: Repetition, t: float) -> dict:
        if not rep.samples:
            return {}
        return min(rep.samples, key=lambda s: abs(s["t"] - t))

    @staticmethod
    def extreme(rep: Repetition, key: str, fn=max) -> float | None:
        vals = [s[key] for s in rep.samples if s.get(key) is not None]
        return fn(vals) if vals else None
