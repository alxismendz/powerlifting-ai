"""Rutas y utilidades compartidas por los scripts de calibración."""
from __future__ import annotations

import json
import sys
from pathlib import Path
from typing import Any

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "backend"))

DATASETS = ROOT / "datasets"
EXTERNAL = DATASETS / "external"
PROCESSED = DATASETS / "processed"
ANNOTATIONS = DATASETS / "annotations"
REPORTS = DATASETS / "reports"
MODEL = ROOT / "models" / "pose" / "pose_landmarker_full.task"


def original_dir(name: str) -> Path:
    return EXTERNAL / name / "original"


def cache_dir(dataset: str, item: str) -> Path:
    return PROCESSED / dataset / "landmarks" / item


def write_report(name: str, data: dict[str, Any]) -> Path:
    """Falla (ValueError) si alguna métrica es NaN o infinita: un informe con
    valores no finitos no debe guardarse como resultado."""
    REPORTS.mkdir(parents=True, exist_ok=True)
    p = REPORTS / f"{name}.json"
    p.write_text(json.dumps(data, indent=2, ensure_ascii=False, default=float, allow_nan=False), encoding="utf-8")
    print(f"Informe: {p}")
    return p


def mediapipe_estimator(model: Path = MODEL):
    from core.pose.factory import PoseConfig, create_estimator

    if not model.exists():
        raise SystemExit(f"Falta el modelo {model}. Ejecute: python scripts/download_models.py")
    return create_estimator(PoseConfig(backend="mediapipe", mediapipe_model_path=model))
