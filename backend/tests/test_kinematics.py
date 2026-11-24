from dataclasses import dataclass

import pytest

from core.biomechanics.kinematics import (
    Differentiator,
    best_side,
    inclination_from_vertical,
    joint_angle,
    normalized_vertical_offset,
    symmetry_index,
)


@dataclass
class P:
    x: float
    y: float
    confidence: float = 1.0


def test_right_angle():
    pts = {"a": P(0, -1), "b": P(0, 0), "c": P(1, 0)}
    assert joint_angle(pts, "a", "b", "c") == pytest.approx(90.0)


def test_straight_and_folded():
    straight = {"a": P(0, -1), "b": P(0, 0), "c": P(0, 1)}
    assert joint_angle(straight, "a", "b", "c") == pytest.approx(180.0)
    folded = {"a": P(1, 0), "b": P(0, 0), "c": P(1, 0.0001)}
    assert joint_angle(folded, "a", "b", "c") < 0.1


def test_missing_point_returns_none():
    assert joint_angle({"a": P(0, 0), "b": P(1, 1)}, "a", "b", "c") is None


def test_inclination_image_axes():
    # y crece hacia abajo: hombro justo encima de la cadera = 0°
    assert inclination_from_vertical({"hip": P(0, 10), "sh": P(0, 0)}, "hip", "sh") == pytest.approx(0)
    assert inclination_from_vertical({"hip": P(0, 10), "sh": P(10, 0)}, "hip", "sh") == pytest.approx(45)


def test_depth_offset_sign():
    # Cadera más abajo que la rodilla en la imagen -> positivo
    pts = {"hip": P(0, 105), "knee": P(100, 100)}
    assert normalized_vertical_offset(pts, "hip", "knee", "hip", "knee") > 0


def test_symmetry_and_side():
    assert symmetry_index(100, 100) == 0
    assert symmetry_index(90, 110) == pytest.approx(20)
    pts = {"left_hip": P(0, 0, 0.2), "right_hip": P(0, 0, 0.9)}
    assert best_side(pts, ("hip",)) == "right"


def test_differentiator():
    d = Differentiator()
    assert d(0.0, 0.0) is None
    assert d(10.0, 0.5) == pytest.approx(20.0)
