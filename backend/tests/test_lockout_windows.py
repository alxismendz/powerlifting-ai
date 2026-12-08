"""Posición inicial y final reales de cada repetición (antes problema P1/E5).

El bloqueo se mide en ventanas antes del descenso y después del ascenso, no
en el fotograma que cruza el umbral del contador.
"""
from dataclasses import replace

import numpy as np

from core.biomechanics.filters import SmoothedPoint
from core.biomechanics.phases import RepetitionCounter
from core.exercises.registry import create_analyzer, load_config
from core.pose.fake_estimator import FakePoseEstimator


def _run_fake_squat(cfg, frames=300, fps=30):
    an = create_analyzer("squat", cfg)
    est, img = FakePoseEstimator(period_s=2.5), np.zeros((720, 480, 3), np.uint8)
    states = set()
    for i in range(frames):
        ts = int(i * 1000 / fps)
        pts = {n: SmoothedPoint(x, y, c) for n, (x, y, c) in est.estimate(img, ts).to_pixels().items()}
        states.add(an.process(pts, ts / 1000).rep_state)
    return an, states


def test_squat_lockout_features_measure_real_lockout():
    cfg = replace(load_config("squat"), high=150.0, low=110.0)
    an, states = _run_fake_squat(cfg)
    f = an.rep_results[0]["features"]
    # El simulador extiende la rodilla hasta ~180° entre repeticiones.
    assert f["knee_angle_start"] > 175 and f["knee_angle_end"] > 175
    assert {"reposo", "en_movimiento", "zona_critica", "bloqueo_final"} <= states
    rep = an.rep_results[0]
    assert rep["start_t"] < rep["turn_t"] < rep["end_t"]
    assert f["time_to_critical_point_s"] > 0 and f["time_from_critical_point_s"] > 0


def test_without_windows_lockout_is_not_evaluable():
    # Sin ventanas la posición inicial no se observa: no se inventa un valor.
    cfg = replace(load_config("squat"), high=150.0, low=110.0, pre_window_s=0.0, post_window_s=0.0)
    an, _ = _run_fake_squat(cfg)
    f = an.rep_results[0]["features"]
    assert f["knee_angle_start"] is None
    rules = {r["rule_id"]: r["status"] for r in an.rep_results[0]["rules"]}
    # Con umbral activo, una medida ausente da "no_evaluable" (nunca un veredicto).
    assert rules["squat_lockout_start"] == "no_evaluable"


def test_pending_rep_is_delivered_on_flush():
    c = RepetitionCounter(high=160, low=100, pre_window_s=0.5, post_window_s=1.0)
    signal = [170] * 10 + list(range(170, 90, -10)) + list(range(90, 175, 10)) + [175] * 3
    out = [c.update(v, i * 0.1, {"t": i * 0.1, "v": v}) for i, v in enumerate(signal)]
    assert c.count == 1 and not any(out) and c.pending  # aún observa la posición final
    rep = c.flush()
    assert rep is not None and rep.pre_samples and max(s["v"] for s in rep.post_samples) == 175
    assert all(rep.start_t - s["t"] <= 0.5 for s in rep.pre_samples)
    assert c.flush() is None  # idempotente


def test_next_rep_closes_previous_window_early():
    c = RepetitionCounter(high=160, low=100, pre_window_s=1.0, post_window_s=5.0)
    one = [170] * 3 + list(range(170, 90, -10)) + list(range(90, 175, 10))
    done = [r for i, v in enumerate(one * 2) if (r := c.update(v, i * 0.1, {"t": i * 0.1, "v": v}))]
    assert c.count == 2 and len(done) == 1 and done[0].index == 1


def test_analyzer_flush_evaluates_pending_rep():
    cfg = replace(load_config("squat"), high=150.0, low=110.0, post_window_s=60.0)
    an, _ = _run_fake_squat(cfg, frames=80)  # una repetición, ventana final aún abierta
    assert an.rep_results == []
    rep = an.flush()
    assert rep is not None and rep["index"] == 1 and an.summary()["reps"] == [rep]
