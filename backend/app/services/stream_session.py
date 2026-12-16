"""Sesión de streaming (una conexión del teléfono).

Adapta el protocolo de red a la cadena del núcleo (``core.pipeline``):
controla el orden de los fotogramas, decodifica el JPEG, llama a
``FramePipeline`` y arma el mensaje de respuesta. No conoce el WebSocket ni la
base de datos.
"""
from __future__ import annotations

import time
from dataclasses import dataclass, field
from typing import Any

from app.api.protocol import FrameHeader
from app.core.config import Settings
from app.services.diagnostics import SessionDiagnostics
from app.storage.files import SessionRecorder
from core.exercises.base import ExerciseAnalyzer
from core.pipeline import FramePipeline
from core.pose.base import PoseEstimator
from core.pose.skeleton import CONNECTIONS, JOINTS
from core.vision.frame_decoder import decode_jpeg, prepare_frame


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
        self.pipeline = FramePipeline(estimator, analyzer, settings.signal_config())
        self.recorder = recorder
        self.stats = SessionStats()
        self.diagnostics = SessionDiagnostics()

    @property
    def estimator(self) -> PoseEstimator:
        return self.pipeline.estimator

    @property
    def analyzer(self) -> ExerciseAnalyzer:
        return self.pipeline.analyzer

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
            "counter_status": self.analyzer.config.counter_status,
            # Espera inicial del contador: el cliente pide a la persona quedarse
            # quieta en la posición inicial mientras rep_state == "esperando".
            "counter_arm_s": self.analyzer.config.arm_s,
            "recommended_view": self.analyzer.config.recommended_view,
            "view": self.analyzer.config.view,
        }

    def process_frame(self, header: FrameHeader, jpeg: bytes) -> dict[str, Any]:
        t_start = time.perf_counter()
        if header.seq <= self.stats.last_seq:
            # Fotograma atrasado (reintento tras reconexión): se ignora.
            self.stats.dropped_out_of_order += 1
            return {"type": "skip", "seq": header.seq, "reason": "fuera_de_orden"}
        self.stats.last_seq = header.seq

        bgr = decode_jpeg(jpeg)
        input_size = (bgr.shape[1], bgr.shape[0])
        rgb = prepare_frame(bgr, header.rotation, False, self.settings.max_input_side)
        t_decoded = time.perf_counter()

        r = self.pipeline.process(rgb, header.ts)  # ts = tiempo de captura en el teléfono (ms)
        t_end = time.perf_counter()
        pose, analysis = r.pose, r.analysis

        self.stats.frames += 1
        self.stats.detected += int(pose.detected)
        self.stats.inference_ms_total += pose.inference_ms

        w, h = pose.image_width, pose.image_height
        landmarks = {
            name: [round(p.x / w, 4), round(p.y / h, 4), round(p.confidence, 3), int(p.interpolated)]
            for name, p in r.points.items()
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
            "rep_state": analysis.rep_state,
            "reps": analysis.reps,
            "counter_enabled": analysis.counter_enabled,
            "feedback": analysis.feedback,
            "timing_ms": {
                "decode": round((t_decoded - t_start) * 1000, 1),
                "inference": round(r.pose_ms, 1),
                "analysis": round(r.analysis_ms, 1),
                "total": round((t_end - t_start) * 1000, 1),
            },
        }
        if analysis.completed_rep is not None:
            message["completed_rep"] = analysis.completed_rep
        self.diagnostics.record(
            jpeg_bytes=len(jpeg), input_size=input_size, processed_size=(w, h),
            rotation=header.rotation, ts_ms=header.ts, detected=pose.detected,
            points=r.points, timing_ms=message["timing_ms"],
            phone_conversion_ms=header.conv_ms, phone_rtt_ms=header.rtt_ms,
            phone_lost=header.lost, phone_stale=header.stale,
        )
        if self.recorder is not None:
            self.recorder.record(
                header.seq, header.ts / 1000.0,
                {"detected": pose.detected, "image": {"w": w, "h": h}, "landmarks": landmarks,
                 "metrics": metrics}, jpeg,
            )
        return message

    def flush_pending(self) -> list[dict[str, Any]]:
        """Repeticiones que esperaban su posición final al terminar la sesión."""
        rep = self.analyzer.flush()
        return [rep] if rep is not None else []

    def summary(self) -> dict[str, Any]:
        s = self.analyzer.summary()
        s.update({
            "type": "summary",
            "mean_inference_ms": self.stats.mean_inference_ms,
            "frames_received": self.stats.frames,
            "duration_s": round(time.time() - self.stats.started, 1),
            "dropped_out_of_order": self.stats.dropped_out_of_order,
            "diagnostics": self.diagnostics.to_dict(),
        })
        return s

    def close(self) -> None:
        self.pipeline.close()
