import pytest

from core.evaluation.rules import RuleEngine, RuleKind, RuleSpec, RuleStatus
from core.exercises.registry import EXERCISES, load_config


def _rule(**kw):
    base = dict(id="r", description="d", feature="f", comparator=">=", threshold=10.0,
                kind="reglamentario", source="s", feedback_fail="mal", feedback_pass="bien")
    base.update(kw)
    return RuleSpec(**base)


def test_statuses():
    engine = RuleEngine([_rule()])
    assert engine.evaluate({"f": 12})[0].status == RuleStatus.PASS
    assert engine.evaluate({"f": 8})[0].status == RuleStatus.FAIL
    assert engine.evaluate({"f": None})[0].status == RuleStatus.NOT_EVALUABLE
    assert RuleEngine([_rule(threshold=None)]).evaluate({"f": 12})[0].status == RuleStatus.NOT_CONFIGURED


def test_result_reports_kind_and_messages():
    d = RuleEngine([_rule(kind="biomecanico")]).evaluate({"f": 8})[0].to_dict()
    assert d["kind"] == "biomecanico" and d["status"] == "no_cumple" and d["message"] == "mal"


def test_invalid_rule_definitions_are_rejected():
    with pytest.raises(ValueError):
        _rule(comparator="==")
    with pytest.raises(ValueError):
        _rule(kind="opinion")
    with pytest.raises(TypeError):  # el tipo de criterio es obligatorio
        RuleSpec(id="r", description="d", feature="f", comparator=">=", threshold=1.0)


def test_configs_classify_every_rule():
    kinds = {r.id: r.kind for ex in EXERCISES for r in load_config(ex).rules}
    assert kinds["squat_trunk_inclination"] == RuleKind.BIOMECHANICAL
    assert kinds["bench_symmetry"] == RuleKind.BIOMECHANICAL
    assert kinds["deadlift_rounded_back"] == RuleKind.BIOMECHANICAL
    assert kinds["deadlift_knees_forward"] == RuleKind.BIOMECHANICAL
    assert sum(k == RuleKind.REGULATORY for k in kinds.values()) == len(kinds) - 4


def test_result_reports_feature_and_comparator():
    # El cliente usa feature y comparator para dibujar el valor frente al umbral.
    for threshold, value in ((10.0, 8), (None, 8), (10.0, None)):
        d = RuleEngine([_rule(threshold=threshold)]).evaluate({"f": value})[0].to_dict()
        assert d["feature"] == "f" and d["comparator"] == ">="


def test_threshold_status_is_never_presumed_validated():
    import pytest

    from core.evaluation.rules import RuleSpec as R

    common = dict(id="r", description="d", feature="f", comparator=">=", kind="biomecanico")
    assert R(**common, threshold=None).threshold_status == "pendiente"
    draft = R(**common, threshold=1.0)
    assert draft.threshold_status == "borrador"
    assert draft.evaluate({"f": 2.0}).to_dict()["threshold_status"] == "borrador"
    assert R(**common, threshold=1.0, threshold_status="validado").threshold_status == "validado"
    with pytest.raises(ValueError):
        R(**common, threshold=None, threshold_status="borrador")
    with pytest.raises(ValueError):
        R(**common, threshold=1.0, threshold_status="definitivo")
