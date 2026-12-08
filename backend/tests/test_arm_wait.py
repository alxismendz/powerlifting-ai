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


def test_estado_esperando_mientras_no_esta_armado():
    c = RepetitionCounter(160, 140, arm_s=1.0)
    c.update(170, 0.0)
    assert c.state == "esperando"
    for i in range(1, 12):
        c.update(170, i * 0.1)
    assert c.armed and c.state == "reposo"


# Peso muerto: en reposo la cadera está flexionada (señal baja).
ACERCAMIENTO = [175] * 5 + [150, 120, 90, 70, 65]  # entra de pie y se agacha a la barra
LEVANTAMIENTO = [65] * 3 + [90, 120, 160, 170, 170, 160, 120, 90, 70] + [65] * 3


def test_inicio_en_reposo_no_cuenta_el_acercamiento_a_la_barra():
    sin = RepetitionCounter(155, 75, rest_high=False, min_duration_s=0.3)
    assert _feed(sin, ACERCAMIENTO + LEVANTAMIENTO) == 2  # comportamiento anterior
    con = RepetitionCounter(155, 75, rest_high=False, min_duration_s=0.3, start_in_rest=True)
    assert _feed(con, ACERCAMIENTO + LEVANTAMIENTO) == 1


def test_inicio_en_reposo_no_cambia_videos_que_empiezan_en_la_barra():
    c = RepetitionCounter(155, 75, rest_high=False, min_duration_s=0.3, start_in_rest=True)
    assert _feed(c, LEVANTAMIENTO + LEVANTAMIENTO) == 2


def test_press_de_banca_no_cuenta_el_desenganche():
    # Codos flexionados en el soporte -> brazos extendidos (desenganche),
    # 2 s quietos y luego dos repeticiones.
    desenganche = [80] * 5 + [100, 130, 160, 170]
    rep = [170, 150, 120, 85, 80, 85, 120, 150, 170, 170]
    sin = RepetitionCounter(135, 90, min_duration_s=0.3)
    assert _feed(sin, desenganche + [170] * 22 + rep + rep) == 3
    cfg = load_config("bench_press")
    con = RepetitionCounter(cfg.high, cfg.low, cfg.rest_high, cfg.min_duration_s,
                            arm_s=cfg.arm_s, start_in_rest=cfg.start_in_rest)
    assert _feed(con, desenganche + [170] * 22 + rep + rep) == 2


def test_configs_de_banca_y_peso_muerto():
    banca, peso = load_config("bench_press"), load_config("deadlift")
    assert (banca.high, banca.low, banca.counter_status) == (135.0, 90.0, "experimental")
    assert banca.arm_s == 2.0 and banca.start_in_rest
    assert banca.params["pause_max_wrist_speed"] == 1.41
    assert peso.start_in_rest and peso.arm_s == 0.0
    assert peso.segmentation().start_in_rest
