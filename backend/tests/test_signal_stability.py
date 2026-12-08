"""Errores E3 (ruido amplificado por la normalización) y E4 (cambio de lado)."""
import random
from dataclasses import dataclass

import pytest

from core.biomechanics.kinematics import ReferenceLength, SideSelector
from core.biomechanics.phases import Repetition
from core.exercises.squat.features import SquatFeatures
from core.exercises.squat.metrics import SquatMetrics


@dataclass
class P:
    x: float
    y: float
    confidence: float = 0.9


def _side_points(side: str, conf: float, hip_y: float = 500.0, thigh: float = 200.0) -> dict:
    return {
        f"{side}_shoulder": P(300, hip_y - 300, conf), f"{side}_hip": P(300, hip_y, conf),
        f"{side}_knee": P(300 + thigh, hip_y, conf), f"{side}_ankle": P(500, 900, conf),
    }


def test_side_selector_ignores_small_alternating_differences():
    sel = SideSelector(("shoulder", "hip", "knee", "ankle"))
    sides = []
    for i in range(40):
        a, b = (0.82, 0.80) if i % 2 else (0.80, 0.82)
        pts = {**_side_points("left", a), **_side_points("right", b)}
        sides.append(sel.update(pts))
    assert len(set(sides)) == 1  # antes (best_side) alternaba en cada fotograma


def test_side_selector_switches_on_sustained_difference_or_occlusion():
    sel = SideSelector(("shoulder", "hip", "knee", "ankle"), margin=0.1, hold_frames=5)
    both = {**_side_points("left", 0.9), **_side_points("right", 0.5)}
    assert sel.update(both) == "left"
    flipped = {**_side_points("left", 0.5), **_side_points("right", 0.9)}
    assert [sel.update(flipped) for _ in range(5)][-2:] == ["left", "right"]
    assert sel.update(_side_points("left", 0.6)) == "left"  # lado derecho desaparece: cambio inmediato


def test_reference_length_is_running_median():
    ref = ReferenceLength(window=5)
    assert ref.update("thigh", None) is None
    for v in (100, 102, 98, 500, 101):  # un valor atípico no mueve la mediana
        out = ref.update("thigh", v)
    assert out == 101
    assert ref.update("thigh", None) == 101  # sin medida: conserva la referencia


def test_thigh_length_noise_does_not_fake_a_double_bounce():
    """Ascenso monótono del hombro con ±2 % de ruido en la longitud del muslo."""
    rng = random.Random(0)
    m = SquatMetrics()
    samples = []
    for i in range(60):
        t = i / 8  # frecuencia de la app en vivo (la regla solo se evalúa entre 3 y 12 FPS)
        shoulder_y = 400 - i * 2.0  # sube sin retroceso (y decrece)
        thigh = 200 * (1 + rng.uniform(-0.02, 0.02))
        pts = {"right_shoulder": P(300, shoulder_y), "right_hip": P(300, 500),
               "right_knee": P(300 + thigh, 500), "right_ankle": P(500, 900)}
        samples.append({"t": t, **m.compute(pts, t)})
    rep = Repetition(1, 0.0, 0.0, samples[-1]["t"], 90.0, samples)
    reversal = SquatFeatures().extract(rep)["ascent_reversal"]
    # Con y/muslo del mismo fotograma (versión anterior) el retroceso falso era 0,038 muslos.
    assert reversal == pytest.approx(0.0, abs=0.01)
