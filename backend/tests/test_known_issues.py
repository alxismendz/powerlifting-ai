"""Defectos conocidos documentados en el informe de auditoría.

Se marcan ``xfail(strict=True)``: cuando se corrijan (etapa 8) la prueba
pasará, pytest lo señalará y habrá que quitar la marca.
"""
from dataclasses import replace

import numpy as np
import pytest

from core.biomechanics.filters import SmoothedPoint
from core.exercises.registry import create_analyzer, load_config
from core.pose.fake_estimator import FakePoseEstimator


@pytest.mark.xfail(strict=True, reason="P1: el bloqueo se mide en el cruce del umbral del contador")
def test_squat_lockout_features_measure_real_lockout():
    cfg = replace(load_config("squat"), high=150.0, low=110.0)
    an = create_analyzer("squat", cfg)
    est, img = FakePoseEstimator(period_s=2.5), np.zeros((720, 480, 3), np.uint8)
    for i in range(300):
        ts = int(i * 1000 / 30)
        pts = {n: SmoothedPoint(x, y, c) for n, (x, y, c) in est.estimate(img, ts).to_pixels().items()}
        an.process(pts, ts / 1000)
    f = an.rep_results[0]["features"]
    # El simulador extiende la rodilla hasta ~180° entre repeticiones.
    assert f["knee_angle_start"] > 175 and f["knee_angle_end"] > 175
