"""Registro de ejercicios disponibles.

Para añadir uno nuevo: crear su carpeta con ``metrics.py``, ``features.py`` y
``config.yaml`` y registrarlo aquí.
"""
from __future__ import annotations

from pathlib import Path

from core.evaluation.extractors import FeatureExtractor, MetricsExtractor
from core.exercises.base import ExerciseAnalyzer, ExerciseConfig
from core.exercises.bench_press.features import BenchPressFeatures
from core.exercises.bench_press.metrics import BenchPressMetrics
from core.exercises.deadlift.features import DeadliftFeatures
from core.exercises.deadlift.metrics import DeadliftMetrics
from core.exercises.squat.features import SquatFeatures
from core.exercises.squat.metrics import SquatMetrics

_BASE = Path(__file__).resolve().parent

EXERCISES: dict[str, tuple[type[MetricsExtractor], type[FeatureExtractor]]] = {
    "squat": (SquatMetrics, SquatFeatures),
    "bench_press": (BenchPressMetrics, BenchPressFeatures),
    "deadlift": (DeadliftMetrics, DeadliftFeatures),
}


def load_config(exercise_id: str) -> ExerciseConfig:
    if exercise_id not in EXERCISES:
        raise KeyError(f"Ejercicio no soportado: {exercise_id}")
    return ExerciseConfig.load(_BASE / exercise_id / "config.yaml")


def create_analyzer(exercise_id: str, config: ExerciseConfig | None = None) -> ExerciseAnalyzer:
    cfg = config or load_config(exercise_id)
    metrics_cls, features_cls = EXERCISES[exercise_id]
    return ExerciseAnalyzer(cfg, metrics_cls(), features_cls(cfg.params))


def describe_all() -> list[dict]:
    out = []
    for ex_id in EXERCISES:
        cfg = load_config(ex_id)
        out.append({
            "id": cfg.id,
            "name": cfg.name,
            "recommended_view": cfg.recommended_view,
            "counter_configured": cfg.high is not None and cfg.low is not None,
            "counter_status": cfg.counter_status,
            "rules": [
                {"id": r.id, "description": r.description, "kind": r.kind.value, "source": r.source,
                 "configured": r.threshold is not None, "threshold_status": r.threshold_status}
                for r in cfg.rules
            ],
        })
    return out
