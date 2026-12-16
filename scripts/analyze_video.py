"""Análisis fuera de línea con el mismo pipeline del sistema (etapa 6).

Analiza un video grabado o los puntos clave grabados de una sesión del
teléfono y escribe:

* ``frames.csv``: una fila por fotograma (variables, fase, estado, reps).
* ``summary.json``: repeticiones, características, estado de cada regla y
  datos de la fuente y del modelo.
* ``annotated.mp4`` (opcional, ``--annotate``): video con el esqueleto.

Uso (desde la carpeta raíz del proyecto, con el entorno del backend activo)::

    python scripts/analyze_video.py sentadilla.mp4 --exercise squat
    python scripts/analyze_video.py sentadilla.mp4 --exercise squat --annotate
    python scripts/analyze_video.py datasets/raw/<sesion>/landmarks.jsonl --exercise squat

Calibración: ``--counter-high`` y ``--counter-low`` prueban umbrales del
contador SIN modificar ``config.yaml``. Son valores experimentales para
estudiar la señal; los definitivos se fijan en ``config.yaml`` con su
justificación (Capítulo III).
"""
from __future__ import annotations

import argparse
import sys
from dataclasses import replace
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "backend"))

from core.exercises.registry import EXERCISES, create_analyzer, load_config  # noqa: E402
from core.offline import analyze_video, replay_landmarks  # noqa: E402
from core.pipeline import FramePipeline, SignalConfig  # noqa: E402
from core.pose.factory import PoseConfig, create_estimator  # noqa: E402


def _annotator(path: Path, connections):
    import cv2

    state = {"writer": None}

    def on_frame(rgb, r):
        bgr = cv2.cvtColor(rgb, cv2.COLOR_RGB2BGR)
        h, w = bgr.shape[:2]
        if state["writer"] is None:
            state["writer"] = cv2.VideoWriter(str(path), cv2.VideoWriter_fourcc(*"mp4v"), 30, (w, h))
        pts = {k: (int(p.x), int(p.y)) for k, p in r.points.items()}
        for a, b in connections:
            if a in pts and b in pts:
                cv2.line(bgr, pts[a], pts[b], (255, 120, 40), 3)
        for name, p in r.points.items():
            cv2.circle(bgr, pts[name], 5, (150, 150, 150) if p.interpolated else (180, 230, 30), -1)
        a = r.analysis
        txt = f"reps={a.reps} fase={a.phase.value} estado={a.rep_state}"
        cv2.putText(bgr, txt, (10, 25), cv2.FONT_HERSHEY_SIMPLEX, 0.6, (255, 255, 255), 2)
        state["writer"].write(bgr)

    def close():
        if state["writer"] is not None:
            state["writer"].release()

    return on_frame, close


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("source", type=Path, help="video (.mp4, .avi, ...) o landmarks.jsonl")
    ap.add_argument("--exercise", required=True, choices=sorted(EXERCISES))
    ap.add_argument("--view", choices=["lateral", "frontal"],
                    help="vista de la cámara (por defecto, la predeterminada del ejercicio)")
    ap.add_argument("--out", type=Path, help="carpeta de salida (por defecto: datasets/processed/<nombre>)")
    ap.add_argument("--rotate", type=int, default=0, choices=[0, 90, 180, 270],
                    help="grados horarios para poner el video vertical")
    ap.add_argument("--backend", default="mediapipe", choices=["mediapipe", "yolo", "fake"])
    ap.add_argument("--model", type=Path, default=ROOT / "models/pose/pose_landmarker_full.task")
    ap.add_argument("--max-side", type=int, default=960)
    ap.add_argument("--annotate", action="store_true", help="escribe annotated.mp4 con el esqueleto")
    ap.add_argument("--counter-high", type=float, help="umbral alto experimental del contador")
    ap.add_argument("--counter-low", type=float, help="umbral bajo experimental del contador")
    a = ap.parse_args()

    cfg = load_config(a.exercise, a.view)
    overrides = {}
    if a.counter_high is not None:
        overrides["high"] = a.counter_high
    if a.counter_low is not None:
        overrides["low"] = a.counter_low
    if overrides:
        cfg = replace(cfg, **overrides)
        print(f"Umbrales experimentales del contador: high={cfg.high} low={cfg.low}")
    analyzer = create_analyzer(a.exercise, cfg)
    out = a.out or ROOT / "datasets" / "processed" / a.source.stem

    if a.source.suffix == ".jsonl":
        result = replay_landmarks(a.source, analyzer)
    else:
        if a.backend == "yolo":
            pose_cfg = PoseConfig(backend="yolo", yolo_model_path=a.model)
        else:
            pose_cfg = PoseConfig(backend=a.backend, mediapipe_model_path=a.model)
        pipeline = FramePipeline(create_estimator(pose_cfg), analyzer, SignalConfig())
        on_frame = close = None
        if a.annotate:
            from core.pose.skeleton import CONNECTIONS

            out.mkdir(parents=True, exist_ok=True)
            on_frame, close = _annotator(out / "annotated.mp4", CONNECTIONS)
        try:
            result = analyze_video(a.source, pipeline, a.rotate, a.max_side, on_frame)
        finally:
            pipeline.close()
            if close:
                close()
    paths = result.write(out)
    s = result.summary
    print(f"Fotogramas: {s['frames']} | con pose: {s['detection_rate']:.1%} | repeticiones: {s['repetitions']}"
          f" | conteo {s.get('counter_status', 'activo') if s['counter_enabled'] else 'desactivado (umbrales null)'}")
    for name, p in paths.items():
        print(f"  {name}: {p}")


if __name__ == "__main__":
    main()
