"""Reglas nuevas del peso muerto y rango de FPS de 'sin descenso'."""
from dataclasses import dataclass

import pytest

from core.biomechanics.phases import Repetition
from core.evaluation.extractors import FeatureExtractor
from core.exercises.deadlift.features import DeadliftFeatures
from core.exercises.deadlift.metrics import DeadliftMetrics
from core.exercises.registry import load_config


@dataclass
class P:
    x: float
    y: float
    confidence: float = 1.0
    interpolated: bool = False


def _points(knee_x=480.0, ear=(330.0, 180.0)):
    """Persona de perfil mirando a +x (punta del pie a la derecha del talón)."""
    return {
        "right_shoulder": P(320, 300), "right_hip": P(300, 500), "right_knee": P(knee_x, 650),
        "right_ankle": P(450, 850), "right_heel": P(420, 870), "right_foot_index": P(520, 870),
        "right_wrist": P(400, 600), "right_ear": P(*ear),
    }


def test_rodilla_por_delante_de_la_punta_es_positiva():
    m = DeadliftMetrics()
    detras = m.compute(_points(knee_x=480), 0.0)["knee_forward"]
    delante = DeadliftMetrics().compute(_points(knee_x=560), 0.0)["knee_forward"]
    assert detras < 0 < delante


def test_espalda_recta_frente_a_redondeada():
    recta = DeadliftMetrics().compute(_points(ear=(340, 100)), 0.0)  # cadera-hombro-oreja alineados
    curva = DeadliftMetrics().compute(_points(ear=(420, 180)), 0.0)  # cabeza adelantada respecto del tronco
    assert recta["back_angle"] > curva["back_angle"]
    assert recta["back_angle"] == pytest.approx(180, abs=3)


def _rep(fps, n=20, dip=0.0):
    samples = [{"t": i / fps, "wrist_y_norm": 3.0 - 0.05 * i + (dip if i == 10 else 0.0)} for i in range(n)]
    return Repetition(1, 0.0, samples[-1]["t"], samples[-1]["t"], 170.0, samples)


def test_sin_descenso_solo_en_el_rango_de_fps_calibrado():
    f = DeadliftFeatures()
    assert f.extract(_rep(8, dip=0.2))["ascent_reversal"] == pytest.approx(0.15, abs=1e-6)
    assert f.extract(_rep(30, dip=0.2))["ascent_reversal"] is None  # fuera del rango: no evaluable
    assert FeatureExtractor.samples_fps([{"t": 0.0}, {"t": 0.5}, {"t": 1.0}]) == pytest.approx(2.0)


def test_config_de_peso_muerto_tiene_las_reglas_nuevas():
    rules = {r.id: r for r in load_config("deadlift").rules}
    assert {"deadlift_rounded_back", "deadlift_knees_forward"} <= set(rules)
    assert rules["deadlift_rounded_back"].feature == "min_back_angle"
    assert rules["deadlift_knees_forward"].feature == "max_knee_forward"
