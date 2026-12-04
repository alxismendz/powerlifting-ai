from dataclasses import replace

import numpy as np

from core.biomechanics.filters import SmoothedPoint
from core.exercises.base import RuleStatus
from core.exercises.registry import EXERCISES, create_analyzer, describe_all, load_config
from core.pose.fake_estimator import FakePoseEstimator


def test_all_configs_load_and_thresholds_pending():
    for ex in EXERCISES:
        cfg = load_config(ex)
        assert cfg.rules, ex
        # Ningún umbral activo se presenta como validado: los muestrales
        # activados por decisión del autor (docs/11) van como "borrador".
        assert all(r.threshold is None or r.threshold_status == "borrador" for r in cfg.rules)
    # squat_depth sigue solo como referencia (docs/11, docs/14): con el centro
    # articular casi todas las repeticiones fallarían.
    hidden = {"squat_depth"}
    for ex in EXERCISES:
        assert all(r.threshold is None for r in load_config(ex).rules if r.id in hidden)
    assert {d["id"] for d in describe_all()} == set(EXERCISES)


def _run_fake_squat(cfg, seconds=10.0, fs=30):
    est = FakePoseEstimator(period_s=2.5)
    an = create_analyzer("squat", cfg)
    img = np.zeros((720, 480, 3), np.uint8)
    for i in range(int(seconds * fs)):
        ts = int(i * 1000 / fs)
        pose = est.estimate(img, ts)
        pts = {n: SmoothedPoint(x, y, c) for n, (x, y, c) in pose.to_pixels().items()}
        an.process(pts, ts / 1000)
    return an


def test_squat_metrics_and_not_configured_rules():
    cfg = load_config("squat")
    cfg = replace(cfg, high=150.0, low=110.0)  # umbrales de conteo solo para la prueba
    an = _run_fake_squat(cfg)
    assert an.counter.count >= 3
    rep = an.rep_results[0]
    assert rep["features"]["max_depth_offset"] > 0  # el simulador baja la cadera bajo la rodilla
    by_id = {r["rule_id"]: r for r in rep["rules"]}
    # squat_depth sigue sin umbral; las activas llevan threshold_status "borrador".
    assert by_id["squat_depth"]["status"] == RuleStatus.NOT_CONFIGURED.value
    for r in rep["rules"]:
        if r["status"] != RuleStatus.NOT_CONFIGURED.value:
            assert r["threshold_status"] == "borrador"


def test_squat_rule_evaluates_when_configured():
    cfg = load_config("squat")
    rules = [replace(r, threshold=0.0) if r.id == "squat_depth" else r for r in cfg.rules]
    cfg = replace(cfg, high=150.0, low=110.0, rules=rules)
    an = _run_fake_squat(cfg)
    depth = [r for r in an.rep_results[0]["rules"] if r["rule_id"] == "squat_depth"][0]
    assert depth["status"] == RuleStatus.PASS.value


def test_empty_frame_is_safe():
    for ex in EXERCISES:
        res = create_analyzer(ex).process({}, 0.0)
        assert res.reps == 0 and res.metrics == {}


def test_counter_status_is_explicit_and_consistent(tmp_path):
    """El contador activado con datasets públicos se informa como experimental;
    sin umbrales queda desactivado; nunca se acepta un estado desconocido."""
    from pathlib import Path

    import pytest

    from core.exercises.base import ExerciseConfig

    root = Path(__file__).resolve().parents[1] / "core" / "exercises"
    assert ExerciseConfig.load(root / "squat" / "config.yaml").counter_status == "experimental"
    assert ExerciseConfig.load(root / "deadlift" / "config.yaml").counter_status == "experimental"
    assert ExerciseConfig.load(root / "bench_press" / "config.yaml").counter_status == "experimental"

    base = (root / "squat" / "config.yaml").read_text(encoding="utf-8")
    bad = tmp_path / "bad.yaml"
    bad.write_text(base.replace("status: experimental", "status: validadisimo"), encoding="utf-8")
    with pytest.raises(ValueError):
        ExerciseConfig.load(bad)


def test_active_window_trims_idle_time():
    cfg = replace(load_config("squat"), high=150.0, low=110.0)
    s = _run_fake_squat(cfg).summary()
    w = s["active_window"]
    assert w is not None and w["start_t"] <= s["reps"][0]["start_t"] and w["end_t"] >= s["reps"][-1]["end_t"]
    assert create_analyzer("squat").summary()["active_window"] is None  # sin repeticiones
