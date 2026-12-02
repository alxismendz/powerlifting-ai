"""Espera inicial del contador (arm_s)."""
import pytest

from core.biomechanics.phases import RepetitionCounter
from core.exercises.registry import load_config

pytestmark = pytest.mark.espera


def _feed(c, values, dt=0.1):
    for i, v in enumerate(values):
        c.update(v, i * dt, {"t": i * dt})
    c.flush()
    return c.count


REP = [170] * 3 + [150, 130, 120, 130, 150] + [170] * 3


def test_sin_espera_cuenta_movimientos_al_colocarse():
    assert _feed(RepetitionCounter(160, 140, min_duration_s=0.3), REP + [170] * 25 + REP) == 2


def test_espera_ignora_movimientos_antes_de_estar_quieto():
    c = RepetitionCounter(160, 140, min_duration_s=0.3, arm_s=2.0)
    assert _feed(c, REP + [170] * 25 + REP) == 1
    assert c.armed


def test_espera_se_reinicia_sin_senal_y_fuera_de_reposo():
    c = RepetitionCounter(160, 140, arm_s=1.0)
    for i, v in enumerate([170] * 8 + [None] + [170] * 8 + [150] + [170] * 5):
        c.update(v, i * 0.1)
    assert not c.armed
    for i in range(23, 40):
        c.update(170, i * 0.1)
    assert c.armed


def test_arm_cero_mantiene_el_comportamiento_anterior():
    assert RepetitionCounter(160, 140).armed


def test_config_de_sentadilla_lee_arm_s_y_lo_pasa_al_contador():
    cfg = load_config("squat")
    assert (cfg.high, cfg.arm_s) == (150.0, 2.0)  # prueba prospectiva (docs/12)
    assert cfg.segmentation().arm_s == cfg.arm_s
