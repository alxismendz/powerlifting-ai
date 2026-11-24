"""Geometría de las métricas de press de banca y peso muerto con puntos sintéticos."""
from dataclasses import dataclass

import pytest

from core.exercises.bench_press.metrics import BenchPressMetrics
from core.exercises.deadlift.metrics import DeadliftMetrics


@dataclass
class P:
    x: float
    y: float
    confidence: float = 0.9


def test_bench_elbow_angles_and_symmetry():
    pts = {
        "left_shoulder": P(100, 100), "left_elbow": P(100, 200), "left_wrist": P(200, 200),   # 90°
        "right_shoulder": P(400, 100), "right_elbow": P(400, 200), "right_wrist": P(400, 300),  # 180°
    }
    m = BenchPressMetrics().compute(pts, 0.0)
    assert m["elbow_angle_left"] == pytest.approx(90)
    assert m["elbow_angle_right"] == pytest.approx(180)
    assert m["elbow_angle"] == pytest.approx(135)
    assert m["elbow_symmetry_index"] == pytest.approx(90 / 135 * 100)


def test_bench_one_arm_visible_is_safe():
    pts = {"right_shoulder": P(0, 0), "right_elbow": P(0, 100), "right_wrist": P(0, 200)}
    m = BenchPressMetrics().compute(pts, 0.0)
    assert m["elbow_angle"] == pytest.approx(180) and m["elbow_symmetry_index"] is None


def test_deadlift_upright_lockout_geometry():
    # De pie, vista lateral derecha, mirando hacia +x.
    pts = {
        "right_shoulder": P(100, 100), "right_hip": P(100, 300), "right_knee": P(100, 500),
        "right_ankle": P(100, 700), "right_wrist": P(110, 320),
        "right_heel": P(90, 710), "right_foot_index": P(160, 710),
    }
    m = DeadliftMetrics().compute(pts, 0.0)
    assert m["hip_angle"] == pytest.approx(180) and m["knee_angle"] == pytest.approx(180)
    assert m["trunk_inclination"] == pytest.approx(0)
    assert m["shoulder_ahead_of_bar"] < 0  # hombro detrás de la muñeca
