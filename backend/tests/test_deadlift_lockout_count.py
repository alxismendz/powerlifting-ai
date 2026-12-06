"""Peso muerto: conteo en el bloqueo (count_on_turn, 2026-12-06).

La serie suele terminar de pie con la barra: la última repetición alcanza el
bloqueo y no vuelve a la barra, así que antes no se contaba (5 reales -> 4).
"""
from core.biomechanics.phases import RepetitionCounter
from core.exercises.registry import load_config

ACERCAMIENTO = [175] * 5 + [150, 120, 90, 70, 65]
REP = [65] * 3 + [90, 120, 160, 170, 170, 160, 120, 90, 70] + [65] * 3
FINAL_DE_PIE = [65] * 3 + [90, 120, 160, 170] + [175] * 20  # termina de pie


def _counter(**kw):
    return RepetitionCounter(155, 75, rest_high=False, min_duration_s=0.3,
                             pre_window_s=1.0, post_window_s=1.0, start_in_rest=True, **kw)


def _feed(c, values, dt=0.1):
    reps, counts = [], []
    for i, v in enumerate(values):
        r = c.update(v, i * dt, {"t": i * dt, "hip_angle": v})
        counts.append(c.count)
        if r is not None:
            reps.append(r)
    r = c.flush()
    if r is not None:
        reps.append(r)
    return reps, counts


def test_sin_conteo_en_bloqueo_se_pierde_la_ultima_repeticion():
    reps, _ = _feed(_counter(), ACERCAMIENTO + REP * 4 + FINAL_DE_PIE)
    assert len(reps) == 4


def test_conteo_en_bloqueo_cuenta_la_ultima_de_pie():
    c = _counter(count_on_turn=True)
    reps, counts = _feed(c, ACERCAMIENTO + REP * 4 + FINAL_DE_PIE)
    assert c.count == 5 and [r.index for r in reps] == [1, 2, 3, 4, 5]
    # En vivo ya se ve 5 mientras está de pie (antes de terminar la sesión).
    assert counts[-1] == 5
    assert reps[-1].extreme_value == 175


def test_conteo_en_bloqueo_no_cambia_las_repeticiones_intermedias():
    valores = ACERCAMIENTO + REP * 3
    antes, _ = _feed(_counter(), valores)
    despues, _ = _feed(_counter(count_on_turn=True), valores)
    assert [(r.index, r.start_t, r.turn_t, r.end_t, len(r.samples)) for r in antes] == \
           [(r.index, r.start_t, r.turn_t, r.end_t, len(r.samples)) for r in despues]


def test_tiron_rapido_se_cuenta_al_cumplir_la_duracion_minima():
    # Llega al bloqueo en 0,2 s (< 0,3 s) y se queda de pie: se cuenta después.
    c = _counter(count_on_turn=True)
    _, counts = _feed(c, [65] * 5 + [120, 170] + [175] * 10)
    assert counts[6] == 0 and counts[-1] == 1


def test_sin_llegar_al_bloqueo_no_cuenta():
    c = _counter(count_on_turn=True)
    reps, _ = _feed(c, [65] * 5 + [90, 120, 140, 120, 90, 70] + [65] * 5)
    assert c.count == 0 and reps == []


def test_config_de_peso_muerto_cuenta_en_el_bloqueo():
    cfg = load_config("deadlift")
    assert cfg.count_on_turn and cfg.segmentation().count_on_turn
    assert not load_config("squat").count_on_turn
    assert not load_config("bench_press").count_on_turn
