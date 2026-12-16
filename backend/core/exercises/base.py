"""Orquestación de un módulo de ejercicio.

Cada fotograma pasa por cuatro componentes independientes:

1. ``MetricsExtractor`` (propio del ejercicio): variables cinemáticas.
2. ``PhaseSegmenter`` (común): fase instantánea y repeticiones completas.
3. ``FeatureExtractor`` (propio del ejercicio): características por repetición.
4. ``RuleEngine`` (común): reglas declaradas en ``config.yaml``.

``ExerciseAnalyzer`` solo los conecta y acumula resultados. No conoce el
modelo de pose (recibe puntos del esqueleto canónico), ni FastAPI, ni la base
de datos.
"""
from __future__ import annotations

from dataclasses import dataclass, field
from pathlib import Path
from typing import Any

import yaml

from core.biomechanics.phases import Phase, Repetition
from core.evaluation.extractors import FeatureExtractor, MetricsExtractor
from core.evaluation.rules import RuleEngine, RuleSpec, RuleStatus
from core.evaluation.segmentation import PhaseSegmenter, SegmentationConfig

__all__ = ["ExerciseAnalyzer", "ExerciseConfig", "FrameAnalysis", "RuleStatus"]


COUNTER_STATUSES = ("desactivado", "experimental", "validado")


def _counter_status(c: dict[str, Any], path: Path) -> str:
    has_thresholds = c.get("high") is not None and c.get("low") is not None
    status = c.get("status", "experimental" if has_thresholds else "desactivado")
    if status not in COUNTER_STATUSES:
        raise ValueError(f"{path}: counter.status debe ser uno de {COUNTER_STATUSES}")
    if not has_thresholds:
        return "desactivado"
    if status == "desactivado":
        raise ValueError(f"{path}: counter.status 'desactivado' con umbrales definidos")
    return status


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
    pre_window_s: float = 0.0
    post_window_s: float = 0.0
    arm_s: float = 0.0
    start_in_rest: bool = False
    count_on_turn: bool = False
    params: dict[str, Any] = field(default_factory=dict)
    # Estado del contador: "desactivado" (umbrales null), "experimental"
    # (umbrales calibrados con datasets públicos, sin validación propia) o
    # "validado". Se informa al cliente para que lo muestre al usuario.
    counter_status: str = "desactivado"
    # Vista de cámara para la que están pensadas las variables y reglas de
    # este archivo ("lateral" = de perfil, "frontal" = de frente).
    view: str = ""

    @classmethod
    def load(cls, path: Path) -> ExerciseConfig:
        raw = yaml.safe_load(path.read_text(encoding="utf-8"))
        c, d = raw["counter"], raw["direction"]
        try:
            rules = [RuleSpec(**r) for r in raw.get("rules", [])]
        except ValueError as exc:
            raise ValueError(f"{path}: {exc}") from exc
        return cls(
            id=raw["id"], name=raw["name"], recommended_view=raw.get("recommended_view", ""),
            signal=c["signal"], high=c.get("high"), low=c.get("low"),
            rest_high=bool(c.get("rest_high", True)),
            min_duration_s=float(c.get("min_duration_s", 0.0)),
            deadband_per_s=float(d.get("deadband_per_s", 5.0)),
            descending_is_eccentric=bool(d.get("descending_is_eccentric", True)),
            rules=rules, params=raw.get("params", {}) or {},
            pre_window_s=float(c.get("pre_window_s", 0.0)),
            post_window_s=float(c.get("post_window_s", 0.0)),
            arm_s=float(c.get("arm_s", 0.0)),
            start_in_rest=bool(c.get("start_in_rest", False)),
            count_on_turn=bool(c.get("count_on_turn", False)),
            counter_status=_counter_status(c, path),
            view=raw.get("view", ""),
        )

    def segmentation(self) -> SegmentationConfig:
        return SegmentationConfig(
            self.signal, self.high, self.low, self.rest_high, self.min_duration_s,
            self.deadband_per_s, self.descending_is_eccentric,
            self.pre_window_s, self.post_window_s, self.arm_s, self.start_in_rest,
            self.count_on_turn,
        )


@dataclass
class FrameAnalysis:
    metrics: dict[str, float | None]
    phase: Phase
    reps: int
    counter_enabled: bool
    feedback: list[str] = field(default_factory=list)
    completed_rep: dict[str, Any] | None = None
    rep_state: str = "reposo"


class ExerciseAnalyzer:
    def __init__(self, config: ExerciseConfig, metrics: MetricsExtractor, features: FeatureExtractor) -> None:
        self.config = config
        self.metrics = metrics
        self.features = features
        self.segmenter = PhaseSegmenter(config.segmentation())
        self.rules = RuleEngine(config.rules)
        self.rep_results: list[dict[str, Any]] = []
        self.frames = 0
        self.frames_with_pose = 0

    @property
    def exercise_id(self) -> str:
        return self.config.id

    @property
    def required_joints(self) -> tuple[str, ...]:
        return self.metrics.required_joints

    @property
    def counter(self):
        """Contador de repeticiones (expuesto para compatibilidad)."""
        return self.segmenter.counter

    def process(self, points: dict, t: float) -> FrameAnalysis:
        self.frames += 1
        if points:
            self.frames_with_pose += 1
        metrics = self.metrics.compute(points, t) if points else {}
        feedback: list[str] = []
        missing = [j for j in self.required_joints if not self._joint_visible(points, j)]
        if missing:
            feedback.append("No se ven bien: " + ", ".join(missing))

        step = self.segmenter.update(metrics, t)
        completed = None
        if step.completed is not None:
            completed, messages = self._evaluate(step.completed)
            feedback.extend(messages)
        return FrameAnalysis(metrics, step.phase, self.segmenter.count, self.segmenter.enabled,
                             feedback, completed, step.rep_state)

    def _evaluate(self, rep: Repetition) -> tuple[dict[str, Any], list[str]]:
        features = self.features.extract(rep)
        features["duration_s"] = rep.duration_s
        # Tempo: duración hasta el punto crítico y desde él hasta volver al reposo.
        features["time_to_critical_point_s"] = rep.turn_t - rep.start_t
        features["time_from_critical_point_s"] = rep.end_t - rep.turn_t
        results = self.rules.evaluate(features)
        completed = {
            "index": rep.index,
            "start_t": rep.start_t,
            "turn_t": rep.turn_t,
            "end_t": rep.end_t,
            "features": features,
            "rules": [r.to_dict() for r in results],
        }
        self.rep_results.append(completed)
        return completed, [r.message for r in results if r.status == RuleStatus.FAIL and r.message]

    def flush(self) -> dict[str, Any] | None:
        """Evalúa la repetición que aún observaba su posición final (fin de sesión)."""
        rep = self.segmenter.flush()
        return self._evaluate(rep)[0] if rep is not None else None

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
            "view": self.config.view,
            "repetitions": self.segmenter.count,
            "counter_enabled": self.segmenter.enabled,
            "counter_status": self.config.counter_status,
            "frames": self.frames,
            "frames_with_pose": self.frames_with_pose,
            "detection_rate": (self.frames_with_pose / self.frames) if self.frames else 0.0,
            "rules_summary": statuses,
            "reps": self.rep_results,
            "active_window": self.active_window(),
        }

    def active_window(self) -> dict[str, float] | None:
        """Recorte automático: desde ``pre_window_s`` antes de la primera
        repetición hasta ``post_window_s`` después de la última. El tiempo de
        espera fuera de esta ventana no interviene en el análisis por
        repetición; los datos crudos no se borran."""
        if not self.rep_results:
            return None
        start = max(0.0, self.rep_results[0]["start_t"] - self.config.pre_window_s)
        end = self.rep_results[-1]["end_t"] + self.config.post_window_s
        return {"start_t": round(start, 3), "end_t": round(end, 3), "duration_s": round(end - start, 3)}
