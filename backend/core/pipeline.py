"""Cadena única de procesamiento de un fotograma.

    imagen RGB + tiempo -> modelo de pose -> píxeles -> control de confianza
    + suavizado -> variables cinemáticas -> fases/repeticiones -> reglas

La usan por igual el streaming en vivo (``app/services/stream_session.py``) y,
desde la etapa 6, el análisis de videos grabados. No depende de FastAPI, del
protocolo de red ni de la base de datos: recibe una imagen ya decodificada y
su marca de tiempo, y devuelve un ``FrameResult``.
"""
from __future__ import annotations

import time
from dataclasses import dataclass

import numpy as np

from core.biomechanics.filters import LandmarkSmoother, SmoothedPoint
from core.exercises.base import ExerciseAnalyzer, FrameAnalysis
from core.pose.base import PoseEstimator, PoseResult


@dataclass(frozen=True)
class SignalConfig:
    """Parámetros de procesamiento de puntos clave (no son criterios técnicos).

    One Euro: 1,0 / 0,05 se mantiene tras la calibración del 2026-12-01 con
    Penn Action (``datasets/reports/filters_penn_action.json``): la mejor
    combinación reducía el error < 1 % y aumentaba el temblor, tanto en
    sentadilla como en press de banca.
    """

    keypoint_min_confidence: float = 0.5
    keypoint_max_hold_frames: int = 3
    one_euro_min_cutoff: float = 1.0
    one_euro_beta: float = 0.05


@dataclass
class FrameResult:
    pose: PoseResult
    points: dict[str, SmoothedPoint]
    analysis: FrameAnalysis
    pose_ms: float
    analysis_ms: float


class FramePipeline:
    def __init__(self, estimator: PoseEstimator, analyzer: ExerciseAnalyzer,
                 signal: SignalConfig | None = None) -> None:
        s = signal or SignalConfig()
        self.estimator = estimator
        self.analyzer = analyzer
        self.smoother = LandmarkSmoother(
            s.keypoint_min_confidence, s.keypoint_max_hold_frames, s.one_euro_min_cutoff, s.one_euro_beta,
        )

    def process(self, rgb: np.ndarray, timestamp_ms: int) -> FrameResult:
        """``timestamp_ms``: instante de captura del fotograma (reloj del origen)."""
        t0 = time.perf_counter()
        pose = self.estimator.estimate(rgb, timestamp_ms)
        t1 = time.perf_counter()
        t = timestamp_ms / 1000.0
        points = self.smoother.update(pose.to_pixels() if pose.detected else {}, t)
        analysis = self.analyzer.process(points, t)
        t2 = time.perf_counter()
        return FrameResult(pose, points, analysis, (t1 - t0) * 1000, (t2 - t1) * 1000)

    def close(self) -> None:
        self.estimator.close()
