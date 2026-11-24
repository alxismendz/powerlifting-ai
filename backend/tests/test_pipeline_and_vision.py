from dataclasses import replace

import numpy as np
import pytest

from core.exercises.registry import create_analyzer, load_config
from core.pipeline import FramePipeline, SignalConfig
from core.pose.fake_estimator import FakePoseEstimator
from core.vision.frame_decoder import FrameDecodeError, decode_jpeg, prepare_frame


def test_prepare_frame_rotation_and_resize():
    bgr = np.zeros((480, 640, 3), np.uint8)
    assert prepare_frame(bgr, 90).shape == (640, 480, 3)
    assert prepare_frame(bgr, 180).shape == (480, 640, 3)
    assert max(prepare_frame(bgr, 0, max_side=320).shape[:2]) == 320


def test_decode_rejects_garbage(jpeg_bytes):
    assert decode_jpeg(jpeg_bytes).shape == (480, 640, 3)
    with pytest.raises(FrameDecodeError):
        decode_jpeg(b"no es un jpeg")


def test_pipeline_runs_without_network_or_database():
    cfg = replace(load_config("squat"), high=150.0, low=110.0)
    pipe = FramePipeline(FakePoseEstimator(period_s=2.5), create_analyzer("squat", cfg), SignalConfig())
    img = np.zeros((720, 480, 3), np.uint8)
    last = None
    for i in range(300):  # 10 s a 30 fps, tiempos del "video"
        last = pipe.process(img, int(i * 1000 / 30))
    assert last.pose.detected and "knee_angle" in last.analysis.metrics
    assert last.analysis.reps >= 3
