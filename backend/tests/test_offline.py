"""Análisis fuera de línea: video y repetición de puntos clave grabados."""
import csv
import json
import subprocess
import sys
from dataclasses import replace
from pathlib import Path

import cv2
import numpy as np

from core.exercises.registry import create_analyzer, load_config
from core.offline import analyze_video, replay_landmarks
from core.pipeline import FramePipeline
from core.pose.fake_estimator import FakePoseEstimator

ROOT = Path(__file__).resolve().parents[2]


def _video(path: Path, frames: int = 150, fps: float = 30.0) -> Path:
    w = cv2.VideoWriter(str(path), cv2.VideoWriter_fourcc(*"MJPG"), fps, (320, 240))
    for i in range(frames):
        img = np.full((240, 320, 3), i % 255, np.uint8)
        w.write(img)
    w.release()
    return path


def _squat_cfg():
    return replace(load_config("squat"), high=150.0, low=110.0)


def test_analyze_video_counts_and_writes_outputs(tmp_path):
    src = _video(tmp_path / "s.avi")
    pipe = FramePipeline(FakePoseEstimator(period_s=2.5), create_analyzer("squat", _squat_cfg()))
    res = analyze_video(src, pipe, rotation=90)
    assert res.summary["frames"] == 150 and res.summary["source"]["rotation"] == 90
    assert res.summary["repetitions"] >= 1 and res.summary["reps"][0]["features"]["knee_angle_start"] > 175
    assert res.rows[1]["t_s"] > res.rows[0]["t_s"]
    paths = res.write(tmp_path / "out")
    rows = list(csv.DictReader(paths["frames"].open()))
    assert len(rows) == 150 and "knee_angle" in rows[0] and "rep_state" in rows[0]
    assert json.loads(paths["summary"].read_text())["exercise"] == "squat"


def test_replay_recorded_landmarks(tmp_path):
    est, img = FakePoseEstimator(period_s=2.5), np.zeros((640, 480, 3), np.uint8)
    lines = []
    for i in range(150):
        ts = int(i * 1000 / 30)
        p = est.estimate(img, ts)
        lm = {n: [p_.x, p_.y, p_.confidence, 0] for n, p_ in p.landmarks.items()}
        lines.append(json.dumps({"seq": i, "t": ts / 1000, "detected": True,
                                 "image": {"w": 480, "h": 640}, "landmarks": lm}))
    f = tmp_path / "landmarks.jsonl"
    f.write_text("\n".join(lines))
    res = replay_landmarks(f, create_analyzer("squat", _squat_cfg()))
    assert res.summary["frames"] == 150 and res.summary["repetitions"] >= 1


def test_replay_rejects_old_recordings_without_image_size(tmp_path):
    f = tmp_path / "old.jsonl"
    f.write_text(json.dumps({"seq": 0, "t": 0, "detected": True, "landmarks": {}}))
    try:
        replay_landmarks(f, create_analyzer("squat"))
    except ValueError as exc:
        assert "tamaño de imagen" in str(exc)
    else:
        raise AssertionError("debía rechazar el archivo")


def test_cli_runs_with_fake_backend(tmp_path):
    src = _video(tmp_path / "v.avi", frames=40)
    r = subprocess.run(
        [sys.executable, str(ROOT / "scripts/analyze_video.py"), str(src), "--exercise", "squat",
         "--backend", "fake", "--out", str(tmp_path / "o"), "--annotate"],
        capture_output=True, text=True, timeout=120,
    )
    assert r.returncode == 0, r.stderr
    # Sentadilla: contador activado como experimental (160/140), nunca "validado".
    assert "conteo experimental" in r.stdout
    assert (tmp_path / "o/frames.csv").exists() and (tmp_path / "o/annotated.mp4").stat().st_size > 0
