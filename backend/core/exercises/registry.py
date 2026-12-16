"""Registro de ejercicios disponibles y de sus vistas de cámara.

Cada ejercicio tiene una vista predeterminada (``config.yaml``, ``metrics.py``
y ``features.py``) y puede tener otra vista con sus propios archivos
(``config_<vista>.yaml``, ``metrics_<vista>.py``, ``features_<vista>.py``):
de frente y de perfil se ven cosas distintas, así que cada vista tiene sus
variables, su señal de contador y sus reglas. Para añadir un ejercicio o una
vista: crear sus archivos y registrarlos aquí.
"""
from __future__ import annotations

from pathlib import Path

from core.evaluation.extractors import FeatureExtractor, MetricsExtractor
from core.exercises.base import ExerciseAnalyzer, ExerciseConfig
from core.exercises.bench_press.features import BenchPressFeatures
from core.exercises.bench_press.features_lateral import BenchPressLateralFeatures
from core.exercises.bench_press.metrics import BenchPressMetrics
from core.exercises.bench_press.metrics_lateral import BenchPressLateralMetrics
from core.exercises.deadlift.features import DeadliftFeatures
from core.exercises.deadlift.features_frontal import DeadliftFrontalFeatures
from core.exercises.deadlift.metrics import DeadliftMetrics
from core.exercises.deadlift.metrics_frontal import DeadliftFrontalMetrics
from core.exercises.squat.features import SquatFeatures
from core.exercises.squat.features_frontal import SquatFrontalFeatures
from core.exercises.squat.metrics import SquatMetrics
from core.exercises.squat.metrics_frontal import SquatFrontalMetrics

_BASE = Path(__file__).resolve().parent

#: Vistas de cámara conocidas y su nombre visible.
VIEWS: dict[str, str] = {"lateral": "De perfil", "frontal": "De frente"}

_Parts = tuple[type[MetricsExtractor], type[FeatureExtractor], str]

#: ejercicio -> vista -> (métricas, características, archivo de configuración).
#: La primera vista de cada ejercicio es la predeterminada.
EXERCISE_VIEWS: dict[str, dict[str, _Parts]] = {
    "squat": {
        "lateral": (SquatMetrics, SquatFeatures, "config.yaml"),
        "frontal": (SquatFrontalMetrics, SquatFrontalFeatures, "config_frontal.yaml"),
    },
    "bench_press": {
        "frontal": (BenchPressMetrics, BenchPressFeatures, "config.yaml"),
        "lateral": (BenchPressLateralMetrics, BenchPressLateralFeatures, "config_lateral.yaml"),
    },
    "deadlift": {
        "lateral": (DeadliftMetrics, DeadliftFeatures, "config.yaml"),
        "frontal": (DeadliftFrontalMetrics, DeadliftFrontalFeatures, "config_frontal.yaml"),
    },
}

#: Vista predeterminada de cada ejercicio (compatibilidad: clientes sin vista).
EXERCISES: dict[str, tuple[type[MetricsExtractor], type[FeatureExtractor]]] = {
    ex: next(iter(views.values()))[:2] for ex, views in EXERCISE_VIEWS.items()
}


def default_view(exercise_id: str) -> str:
    if exercise_id not in EXERCISE_VIEWS:
        raise KeyError(f"Ejercicio no soportado: {exercise_id}")
    return next(iter(EXERCISE_VIEWS[exercise_id]))


def _parts(exercise_id: str, view: str | None) -> _Parts:
    views = EXERCISE_VIEWS.get(exercise_id)
    if views is None:
        raise KeyError(f"Ejercicio no soportado: {exercise_id}")
    v = view or default_view(exercise_id)
    if v not in views:
        raise KeyError(f"Vista no disponible para {exercise_id}: {v} (hay: {', '.join(views)})")
    return views[v]


def load_config(exercise_id: str, view: str | None = None) -> ExerciseConfig:
    return ExerciseConfig.load(_BASE / exercise_id / _parts(exercise_id, view)[2])


def create_analyzer(exercise_id: str, config: ExerciseConfig | None = None,
                    view: str | None = None) -> ExerciseAnalyzer:
    """``view`` None = la vista de ``config`` o, sin config, la predeterminada."""
    v = view or (config.view if config is not None else None) or default_view(exercise_id)
    metrics_cls, features_cls, _ = _parts(exercise_id, v)
    cfg = config or load_config(exercise_id, v)
    return ExerciseAnalyzer(cfg, metrics_cls(), features_cls(cfg.params))


def _describe(cfg: ExerciseConfig) -> dict:
    return {
        "id": cfg.id,
        "name": cfg.name,
        "view": cfg.view,
        "recommended_view": cfg.recommended_view,
        "counter_configured": cfg.high is not None and cfg.low is not None,
        "counter_status": cfg.counter_status,
        "rules": [
            {"id": r.id, "description": r.description, "kind": r.kind.value, "source": r.source,
             "configured": r.threshold is not None, "threshold_status": r.threshold_status}
            for r in cfg.rules
        ],
    }


def describe_all() -> list[dict]:
    """Un elemento por ejercicio (su vista predeterminada, como antes) con la
    lista ``views`` de todas sus vistas y su propia descripción."""
    out = []
    for ex_id, views in EXERCISE_VIEWS.items():
        entry = _describe(load_config(ex_id))
        entry["default_view"] = default_view(ex_id)
        entry["views"] = [{**_describe(load_config(ex_id, v)), "view_name": VIEWS[v]} for v in views]
        out.append(entry)
    return out
