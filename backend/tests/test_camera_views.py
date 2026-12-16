"""Vistas de cámara (2026-12-16): frontal en sentadilla y peso muerto, de
perfil en press de banca. Geometría con puntos sintéticos y conteo de
extremo a extremo con el analizador completo."""
import math
from dataclasses import dataclass

import pytest

from core.biomechanics.frontal import knee_valgus, knee_width_ratio, tilt_from_horizontal
from core.exercises.registry import (
    EXERCISE_VIEWS,
    EXERCISES,
    create_analyzer,
    default_view,
    describe_all,
    load_config,
)


@dataclass
class P:
    x: float
    y: float
    confidence: float = 0.9


def frontal_person(hip_height: float, knee_in: float = 0.0, shoulder_drop: float = 0.0) -> dict:
    """Persona de frente: pierna (rodilla-tobillo) vertical de 100 px, tobillos
    en y=700. ``hip_height`` en longitudes de pierna; ``knee_in`` px de las
    rodillas hacia la línea media (x=400)."""
    hip_y = 700 - hip_height * 100
    pts = {}
    for side, x in (("left", 460.0), ("right", 340.0)):
        inward = -1 if x > 400 else 1
        pts[f"{side}_ankle"] = P(x, 700)
        pts[f"{side}_knee"] = P(x + inward * knee_in, 600)
        pts[f"{side}_hip"] = P(x + inward * 15, hip_y)
        pts[f"{side}_shoulder"] = P(x + (20 if x > 400 else -20), hip_y - 220 + (shoulder_drop if x > 400 else 0))
        pts[f"{side}_wrist"] = P(x + (10 if x > 400 else -10), hip_y + 40)
    return pts


# --- Registro y configuración ---------------------------------------------
def test_each_exercise_has_both_views_and_keeps_its_default():
    assert {ex: set(v) for ex, v in EXERCISE_VIEWS.items()} == {
        "squat": {"lateral", "frontal"}, "deadlift": {"lateral", "frontal"},
        "bench_press": {"lateral", "frontal"}}
    # Clientes anteriores (sin vista) siguen con la misma vista de antes.
    assert default_view("squat") == "lateral" and default_view("deadlift") == "lateral"
    assert default_view("bench_press") == "frontal"
    assert set(EXERCISES) == set(EXERCISE_VIEWS)
    for ex, views in EXERCISE_VIEWS.items():
        for v in views:
            assert load_config(ex, v).view == v


def test_unknown_view_is_rejected():
    with pytest.raises(KeyError):
        load_config("squat", "cenital")


def test_new_view_rules_are_reference_only_or_reused_drafts():
    """Las medidas nuevas no juzgan (umbral null). En banca de perfil solo se
    reutilizan, en borrador, los umbrales que miden lo mismo que de frente."""
    for ex in ("squat", "deadlift"):
        cfg = load_config(ex, "frontal")
        assert cfg.counter_status == "experimental"
        assert all(r.threshold is None for r in cfg.rules)
    frontal = {r.id: r for r in load_config("bench_press", "frontal").rules}
    for r in load_config("bench_press", "lateral").rules:
        if r.threshold is not None:
            assert r.threshold_status == "borrador"
            assert r.threshold == frontal[r.id].threshold
        else:
            assert r.threshold_status == "pendiente"
    assert "bench_symmetry" not in {r.id for r in load_config("bench_press", "lateral").rules}


def test_describe_all_lists_views():
    d = {e["id"]: e for e in describe_all()}
    assert d["squat"]["default_view"] == "lateral"
    assert [v["view"] for v in d["squat"]["views"]] == ["lateral", "frontal"]
    assert d["bench_press"]["views"][1]["view_name"] == "De perfil"


def test_create_analyzer_uses_view_of_given_config():
    a = create_analyzer("squat", load_config("squat", "frontal"))
    assert a.config.view == "frontal" and a.config.signal == "hip_height"


# --- Geometría frontal ----------------------------------------------------
def test_knee_valgus_sign_does_not_depend_on_mirroring():
    pts = frontal_person(2.0, knee_in=20)
    mid = 400.0
    assert knee_valgus(pts, "left", mid) > 0 and knee_valgus(pts, "right", mid) > 0
    mirrored = {k: P(800 - p.x, p.y) for k, p in pts.items()}
    assert knee_valgus(mirrored, "left", mid) == pytest.approx(knee_valgus(pts, "left", mid))
    out = frontal_person(2.0, knee_in=-20)
    assert knee_valgus(out, "left", mid) < 0


def test_aligned_knees_have_zero_valgus_and_width_ratio_one():
    pts = frontal_person(2.0)
    # Rodilla en la recta cadera-tobillo -> ~0°.
    for side in ("left", "right"):
        h, k, a = pts[f"{side}_hip"], pts[f"{side}_knee"], pts[f"{side}_ankle"]
        k.x = h.x + (k.y - h.y) / (a.y - h.y) * (a.x - h.x)
    assert knee_valgus(pts, "left", 400) == pytest.approx(0, abs=1e-6)
    assert knee_width_ratio(frontal_person(2.0)) == pytest.approx(1.0)
    assert knee_width_ratio(frontal_person(2.0, knee_in=30)) == pytest.approx(60 / 120)


def test_tilt_from_horizontal():
    pts = {"a": P(0, 0), "b": P(100, 100 * math.tan(math.radians(10)))}
    assert tilt_from_horizontal(pts, "a", "b") == pytest.approx(10)
    assert tilt_from_horizontal(pts, "b", "a") == pytest.approx(10)


def test_frontal_metrics_hip_height_and_tilts():
    a = create_analyzer("squat", view="frontal")
    m = a.metrics.compute(frontal_person(2.0, shoulder_drop=12), 0.0)
    assert m["hip_height"] == pytest.approx(2.0)
    assert m["hip_tilt"] == pytest.approx(0)
    assert m["shoulder_tilt"] == pytest.approx(math.degrees(math.atan2(12, 160)))
    assert m["hip_shift"] == pytest.approx(0)
    assert a.metrics.compute({"left_hip": P(1, 1)}, 0.0) == {}


# --- Conteo de extremo a extremo ------------------------------------------
def _run(analyzer, heights, dt=0.1, person=frontal_person):
    for i, h in enumerate(heights):
        analyzer.process(person(h), i * dt)
    analyzer.flush()
    return analyzer.summary()


def _ramp(a, b, n):
    return [a + (b - a) * i / (n - 1) for i in range(n)]


def test_frontal_squat_counts_reps_and_reports_measures():
    rep = _ramp(2.0, 1.1, 8) + [1.1] * 2 + _ramp(1.1, 2.0, 8) + [2.0] * 5
    s = _run(create_analyzer("squat", view="frontal"), [2.0] * 25 + rep * 3 + [2.0] * 15)
    assert s["view"] == "frontal" and s["repetitions"] == 3
    r = s["reps"][0]
    assert r["features"]["min_hip_height"] == pytest.approx(1.1)
    assert r["features"]["max_depth_offset"] == pytest.approx(-0.1)  # cadera 0,1 sobre la rodilla
    assert {x["status"] for x in r["rules"]} == {"no_configurado"}


def test_frontal_deadlift_counts_from_the_bar_and_last_rep_standing():
    approach = [2.0] * 5 + _ramp(2.0, 1.5, 6) + [1.5] * 5
    rep = _ramp(1.5, 2.0, 8) + [2.0] * 3 + _ramp(2.0, 1.5, 8) + [1.5] * 3
    s = _run(create_analyzer("deadlift", view="frontal"), approach + rep * 2 + _ramp(1.5, 2.0, 8) + [2.0] * 20)
    assert s["view"] == "frontal" and s["repetitions"] == 3
    assert s["reps"][0]["features"]["hip_height_at_lockout"] == pytest.approx(2.0)


def side_bench(angle_deg: float) -> dict:
    """Banca de perfil, brazo derecho visible: hombro fijo, brazo hacia abajo
    (hacia el suelo) y antebrazo vertical hacia arriba."""
    s = P(300, 400)
    e = P(300 - 60, 460)  # codo abajo y hacia la cabeza
    # Muñeca a 100 px del codo formando ``angle_deg`` en el codo.
    ang_se = math.atan2(s.y - e.y, s.x - e.x)
    w_ang = ang_se - math.radians(angle_deg)
    w = P(e.x + 100 * math.cos(w_ang), e.y + 100 * math.sin(w_ang))
    return {"right_shoulder": s, "right_elbow": e, "right_wrist": w,
            "left_shoulder": P(310, 395, 0.2), "left_elbow": P(250, 450, 0.2), "left_wrist": P(250, 350, 0.2)}


def test_lateral_bench_uses_near_arm_and_counts():
    a = create_analyzer("bench_press", view="lateral")
    m = a.metrics.compute(side_bench(120), 0.0)
    assert m["elbow_angle"] == pytest.approx(120)
    assert "elbow_symmetry_index" not in m and m["forearm_inclination"] is not None
    rep = _ramp(170, 70, 8) + [70] * 4 + _ramp(70, 170, 8) + [170] * 5
    s = _run(create_analyzer("bench_press", view="lateral"), [170] * 25 + rep * 2 + [170] * 15, person=side_bench)
    assert s["view"] == "lateral" and s["repetitions"] == 2
    f = s["reps"][0]["features"]
    assert "max_symmetry_index" not in f
    assert f["bar_horizontal_travel"] > 0 and f["forearm_inclination_bottom"] is not None
