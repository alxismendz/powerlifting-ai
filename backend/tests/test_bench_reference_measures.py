"""Press de banca: pies apoyados y quietos, cadera en el banco (sin veredicto)."""
import pytest

from core.biomechanics.filters import SmoothedPoint
from core.biomechanics.phases import Repetition
from core.evaluation.rules import RuleStatus
from core.exercises.bench_press.features import BenchPressFeatures
from core.exercises.bench_press.metrics import BenchPressMetrics
from core.exercises.registry import create_analyzer, load_config


def _rep(samples, pre=()):
    return Repetition(1, samples[0]["t"], samples[len(samples) // 2]["t"], samples[-1]["t"], 80.0,
                      list(samples), list(pre), [])


def _s(t, fx=1.0, fy=5.0, hy=3.0):
    return {"t": t, "foot_x_norm": fx, "foot_y_norm": fy, "hip_y_norm": hy, "elbow_angle": 120.0}


def test_pies_y_cadera_quietos_dan_cero():
    f = BenchPressFeatures().extract(_rep([_s(i * 0.1) for i in range(10)], [_s(-0.2), _s(-0.1)]))
    assert f["max_foot_rise"] == 0.0 and f["max_foot_shift"] == 0.0 and f["max_hip_rise"] == 0.0


def test_subida_del_pie_y_de_la_cadera():
    samples = [_s(0.0), _s(0.1, fy=4.8, hy=2.7), _s(0.2, fx=1.3), _s(0.3)]
    f = BenchPressFeatures().extract(_rep(samples, [_s(-0.1)]))
    assert f["max_foot_rise"] == pytest.approx(0.2)
    assert f["max_foot_shift"] == pytest.approx(0.3)
    assert f["max_hip_rise"] == pytest.approx(0.3)


def test_bajar_no_cuenta_como_subida_y_sin_datos_es_none():
    f = BenchPressFeatures().extract(_rep([_s(0.0), _s(0.1, fy=5.5, hy=3.4)], [_s(-0.1)]))
    assert f["max_foot_rise"] == 0.0 and f["max_hip_rise"] == 0.0
    vacio = BenchPressFeatures().extract(_rep([{"t": 0.0}, {"t": 0.1}]))
    assert vacio["max_foot_rise"] is None and vacio["max_foot_shift"] is None and vacio["max_hip_rise"] is None


def _pts(dy_foot=0.0, dy_hip=0.0):
    p = {"right_shoulder": (300, 300), "right_elbow": (300, 380), "right_wrist": (300, 300),
         "right_hip": (500, 310 - dy_hip), "right_knee": (600, 300), "right_ankle": (620, 400),
         "right_heel": (610, 420 - dy_foot)}
    return {n: SmoothedPoint(x, y, 0.0, True) for n, (x, y) in p.items()}


def test_metricas_normalizadas_por_pierna_y_tronco():
    m = BenchPressMetrics()
    a = m.compute(_pts(), 0.0)
    b = m.compute(_pts(dy_foot=20, dy_hip=40), 0.1)
    shank = (20 ** 2 + 100 ** 2) ** 0.5
    trunk = (200 ** 2 + 10 ** 2) ** 0.5
    assert a["foot_y_norm"] - b["foot_y_norm"] == pytest.approx(20 / shank, rel=0.05)
    assert a["hip_y_norm"] - b["hip_y_norm"] == pytest.approx(40 / trunk, rel=0.1)


def test_reglas_de_referencia_sin_veredicto():
    cfg = load_config("bench_press")
    reglas = {r.id: r for r in cfg.rules}
    for rid, feat in (("bench_feet_flat", "max_foot_rise"), ("bench_feet_still", "max_foot_shift"),
                      ("bench_hip_on_bench", "max_hip_rise")):
        assert reglas[rid].feature == feat and reglas[rid].threshold is None
    an = create_analyzer("bench_press", cfg)
    res = {r.rule_id: r for r in an.rules.evaluate({"max_foot_rise": 0.5, "max_foot_shift": 2.0,
                                                    "max_hip_rise": 0.4})}
    for rid in ("bench_feet_flat", "bench_feet_still", "bench_hip_on_bench"):
        assert res[rid].status == RuleStatus.NOT_CONFIGURED
