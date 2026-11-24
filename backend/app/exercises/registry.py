"""Registro de ejercicios disponibles. Para añadir uno nuevo: crear su carpeta
con ``analyzer.py`` + ``config.yaml`` y registrarlo aquí."""
from __future__ import annotations

from pathlib import Path

from app.exercises.base import ExerciseAnalyzer, ExerciseConfig
from app.exercises.bench_press.analyzer import BenchPressAnalyzer
from app.exercises.deadlift.analyzer import DeadliftAnalyzer
from app.exercises.squat.analyzer import SquatAnalyzer

_BASE = Path(__file__).resolve().parent

EXERCISES: dict[str, type[ExerciseAnalyzer]] = {
    "squat": SquatAnalyzer,
    "bench_press": BenchPressAnalyzer,
    "deadlift": DeadliftAnalyzer,
}


def load_config(exercise_id: str) -> ExerciseConfig:
    if exercise_id not in EXERCISES:
        raise KeyError(f"Ejercicio no soportado: {exercise_id}")
    return ExerciseConfig.load(_BASE / exercise_id / "config.yaml")


def create_analyzer(exercise_id: str, config: ExerciseConfig | None = None) -> ExerciseAnalyzer:
    cfg = config or load_config(exercise_id)
    return EXERCISES[exercise_id](cfg)


def describe_all() -> list[dict]:
    out = []
    for ex_id in EXERCISES:
        cfg = load_config(ex_id)
        out.append({
            "id": cfg.id,
            "name": cfg.name,
            "recommended_view": cfg.recommended_view,
            "counter_configured": cfg.high is not None and cfg.low is not None,
            "rules": [
                {"id": r.id, "description": r.description, "source": r.source,
                 "configured": r.threshold is not None}
                for r in cfg.rules
            ],
        })
    return out
