import math

from core.biomechanics.filters import LandmarkSmoother, OneEuroFilter
from core.biomechanics.phases import MotionDirection, Phase, RepetitionCounter


def test_one_euro_reduces_noise():
    f = OneEuroFilter(min_cutoff=1.0, beta=0.0)
    vals = [f(100 + (5 if i % 2 else -5), i / 30) for i in range(60)]
    assert max(vals[30:]) - min(vals[30:]) < 10  # amplitud original 10 -> atenuada


def test_smoother_confidence_gate_and_hold():
    s = LandmarkSmoother(min_confidence=0.5, max_hold_frames=2)
    out = s.update({"knee": (10, 10, 0.9)}, 0.0)
    assert "knee" in out and not out["knee"].interpolated
    out = s.update({"knee": (11, 11, 0.1)}, 0.1)  # baja confianza -> se mantiene
    assert out["knee"].interpolated
    s.update({}, 0.2)
    out = s.update({}, 0.3)  # supera max_hold_frames
    assert "knee" not in out


def _squat_signal(n_reps=3, fs=30, period=2.0):
    t = [i / fs for i in range(int(n_reps * period * fs) + fs)]
    sig = [170 - 50 * (1 - math.cos(2 * math.pi * min(tt, n_reps * period) / period)) for tt in t]
    return t, sig


def test_counter_disabled_without_thresholds():
    c = RepetitionCounter(None, None)
    t, s = _squat_signal()
    for tt, v in zip(t, s, strict=False):
        c.update(v, tt)
    assert not c.enabled and c.count == 0


def test_counter_counts_full_reps_only():
    c = RepetitionCounter(high=160, low=100, rest_high=True, min_duration_s=0.3)
    t, s = _squat_signal(n_reps=3)
    for tt, v in zip(t, s, strict=False):
        c.update(v, tt)
    assert c.count == 3
    assert c.reps[0].extreme_value < 100
    # Movimiento parcial (no cruza low) no cuenta
    c2 = RepetitionCounter(high=160, low=60, rest_high=True)
    for tt, v in zip(t, s, strict=False):
        c2.update(v, tt)
    assert c2.count == 0


def test_counter_rest_low_deadlift():
    c = RepetitionCounter(high=160, low=90, rest_high=False)
    t, s = _squat_signal(n_reps=2)
    inv = [250 - v for v in s]  # señal que parte baja y sube (cadera en peso muerto)
    for tt, v in zip(t, inv, strict=False):
        c.update(v, tt)
    assert c.count == 2


def test_direction():
    d = MotionDirection(deadband_per_s=10)
    assert d.classify(-50) == Phase.ECCENTRIC
    assert d.classify(50) == Phase.CONCENTRIC
    assert d.classify(2) == Phase.STABLE
    assert d.classify(None) == Phase.UNKNOWN
