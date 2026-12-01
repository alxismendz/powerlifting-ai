from app.services.diagnostics import SessionDiagnostics
from core.biomechanics.filters import SmoothedPoint


def test_diagnostics_rates_and_fps():
    clock = iter([0.0, 0.1, 0.2, 0.3, 0.4])
    d = SessionDiagnostics(clock=lambda: next(clock))
    for i in range(5):
        pts = {"right_knee": SmoothedPoint(1, 1, 0.9, interpolated=(i == 4))}
        if i < 3:
            pts["left_knee"] = SmoothedPoint(1, 1, 0.6)
        d.record(jpeg_bytes=2048, input_size=(640, 480), processed_size=(480, 640), rotation=90,
                 ts_ms=i * 100, detected=i != 4, points=pts,
                 timing_ms={"decode": 2.0, "inference": 10.0, "analysis": 1.0, "total": 13.0})
    r = d.to_dict()
    assert r["received_fps"] == 10.0 and r["phone_span_s"] == 0.4 and r["jpeg_kb_mean"] == 2.0
    assert r["pose_rate"] == 0.8
    assert r["joints"]["right_knee"] == {"seen_rate": 0.8, "interpolated_rate": 0.2, "confidence_mean": 0.9}
    assert r["joints"]["left_knee"]["seen_rate"] == 0.6
    assert r["timing_ms_mean"]["inference"] == 10.0


def test_empty_diagnostics():
    r = SessionDiagnostics().to_dict()
    assert r["frames"] == 0 and r["received_fps"] is None and r["joints"] == {}
