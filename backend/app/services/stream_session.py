"""Procesamiento de una sesión de video (una conexión del teléfono).

Cadena por fotograma::

    JPEG -> decodificar/girar -> modelo de pose -> píxeles -> control de
    confianza + suavizado -> variables cinemáticas -> fases/repeticiones ->
    reglas -> mensaje de resultado

Este módulo no sabe nada de WebSocket ni de base de datos: recibe bytes y
devuelve diccionarios. Por eso puede reutilizarse igual desde una API de
carga de videos, un proceso por lotes o un servidor en la nube.
"""
from __future__ import annotations

import time
from dataclasses import dataclass, field
from typing import Any

from app.api.protocol import FrameHeader
from app.biomechanics.filters import LandmarkSmoother
from app.core.config import Settings
from app.exercises.base import ExerciseAnalyzer
from app.pose.base import PoseEstimator
from app.pose.skeleton import CONNECTIONS, JOINTS
from app.storage.files import SessionRecorder
from app.vision.frame_decoder import decode_jpeg, prepare_frame


@dataclass
class SessionStats:
    frames: int = 0
    detected: int = 0
    inference_ms_total: float = 0.0
    last_seq: int = -1
    dropped_out_of_order: int = 0
    started: float = field(default_factory=time.time)

    @property
    def mean_inference_ms(self) -> float | None:
        return self.inference_ms_total / self.frames if self.frames else None


class StreamSession:
    def __init__(
        self,
        settings: Settings,
        estimator: PoseEstimator,
        analyzer: ExerciseAnalyzer,
        recorder: SessionRecorder | None = None,
    ) -> None:
        self.settings = settings
        self.estimator = estimator
        self.analyzer = analyzer
        self.recorder = recorder
        self.smoother = LandmarkSmoother(
            settings.keypoint_min_confidence,
            settings.keypoint_max_hold_frames,
            settings.one_euro_min_cutoff,
            settings.one_euro_beta,
        )
        self.stats = SessionStats()

    def ready_message(self, session_id: str) -> dict[str, Any]:
        info = self.estimator.info
        return {
            "type": "ready",
            "session_id": session_id,
            "exercise": self.analyzer.exercise_id,
            "pose_backend": info.backend,
            "model": {"name": info.name, "version": info.version, "device": info.device},
            "skeleton": list(JOINTS),
            "connections": [list(c) for c in CONNECTIONS],
            "counter_enabled": self.analyzer.counter.enabled,
        }

    def process_frame(self, header: FrameHeader, jpeg: bytes) -> dict[str, Any]:
        t_start = time.perf_counter()
        if header.seq <= self.stats.last_seq:
            # Fotograma atrasado (reintento tras reconexión): se ignora.
            self.stats.dropped_out_of_order += 1
            return {"type": "skip", "seq": header.seq, "reason": "fuera_de_orden"}
        self.stats.last_seq = header.seq

        bgr = decode_jpeg(jpeg)
        rgb = prepare_frame(bgr, header.rotation, False, self.settings.max_input_side)
        t_decoded = time.perf_counter()

        pose = self.estimator.estimate(rgb, header.ts)
        t_pose = time.perf_counter()

        t = header.ts / 1000.0  # tiempo de captura en el teléfono (s)
        smoothed = self.smoother.update(pose.to_pixels() if pose.detected else {}, t)
        analysis = self.analyzer.process(smoothed, t)
        t_end = time.perf_counter()

        self.stats.frames += 1
        self.stats.detected += int(pose.detected)
        self.stats.inference_ms_total += pose.inference_ms

        w, h = pose.image_width, pose.image_height
        landmarks = {
            name: [round(p.x / w, 4), round(p.y / h, 4), round(p.confidence, 3), int(p.interpolated)]
            for name, p in smoothed.items()
        }
        metrics = {k: (round(v, 2) if v is not None else None) for k, v in analysis.metrics.items()}
        message: dict[str, Any] = {
            "type": "pose",
            "seq": header.seq,
            "ts": header.ts,
            "detected": pose.detected,
            "image": {"w": w, "h": h},
            "landmarks": landmarks,
            "metrics": metrics,
            "phase": analysis.phase.value,
            "reps": analysis.reps,
            "counter_enabled": analysis.counter_enabled,
            "feedback": analysis.feedback,
            "timing_ms": {
                "decode": round((t_decoded - t_start) * 1000, 1),
                "inference": round((t_pose - t_decoded) * 1000, 1),
                "analysis": round((t_end - t_pose) * 1000, 1),
                "total": round((t_end - t_start) * 1000, 1),
            },
        }
        if analysis.completed_rep is not None:
            message["completed_rep"] = analysis.completed_rep
        if self.recorder is not None:
            self.recorder.record(
                header.seq, t, {"detected": pose.detected, "landmarks": landmarks, "metrics": metrics},
                jpeg,
            )
        return message

    def summary(self) -> dict[str, Any]:
        s = self.analyzer.summary()
        s.update({
            "type": "summary",
            "mean_inference_ms": self.stats.mean_inference_ms,
            "frames_received": self.stats.frames,
            "duration_s": round(time.time() - self.stats.started, 1),
        })
        return s

    def close(self) -> None:
        self.estimator.close()
