"""Pruebas de las herramientas de calibración (etapa 7).

Usan señales y archivos sintéticos creados en la prueba: verifican el
cálculo de las métricas y los lectores, no el rendimiento del sistema.
"""
from __future__ import annotations

import json
import math
from pathlib import Path

import numpy as np
import pytest

from core.calibration import cache, counter_search, datasets, metrics, penn_eval
from core.calibration.cache import RawFrame
from core.calibration.counter_search import SignalSeries
from core.exercises.registry import create_analyzer
from core.pipeline import SignalConfig


def test_pck_counts_missing_as_wrong():
    gt = np.zeros((1, 3, 2))
    pred = np.array([[[1.0, 0.0], [5.0, 0.0], [np.nan, np.nan]]])
    vis = np.array([[True, True, True]])
    assert metrics.pck(pred, gt, vis, np.array([10.0]), 0.2) == (1, 3)


def test_angle_deg_right_angle_and_straight():
    a, b = np.array([[0.0, 1.0], [0.0, 1.0]]), np.zeros((2, 2))
    c = np.array([[1.0, 0.0], [0.0, -1.0]])
    assert np.allclose(metrics.angle_deg(a, b, c), [90.0, 180.0])


def test_lag_detects_delay():
    t = np.linspace(0, 4 * math.pi, 200)
    ref = np.sin(t)
    delayed = np.concatenate([np.full(3, ref[0]), ref[:-3]])
    assert metrics.lag_frames(delayed, ref) == 3


def test_interval_matching_and_prf():
    tp, fp, fn = metrics.match_intervals([(0, 2), (3, 5), (10, 11)], [(0, 2.2), (3.1, 5), (6, 8)])
    assert (tp, fp, fn) == (2, 1, 1)
    r = metrics.prf(tp, fp, fn)
    assert r["precision"] == pytest.approx(2 / 3) and r["f1"] == pytest.approx(2 / 3)


def test_count_errors_and_auc():
    e = metrics.count_errors([3, 5, 0], [3, 4, 2])
    assert e["mae"] == pytest.approx(1.0) and e["obo"] == pytest.approx(2 / 3) and e["exact"] == pytest.approx(1 / 3)
    assert metrics.auc([3, 4], [1, 2]) == 1.0
    assert metrics.auc([1], [1]) == 0.5


def _squat_signal(reps: int, fps: float = 30.0) -> SignalSeries:
    t = np.arange(0, reps * 2.0 + 1.0, 1 / fps)
    v = np.where(t < reps * 2.0, 125 + 50 * np.cos(np.pi * t), 175.0)  # 175° arriba, 75° abajo
    cycles = [(2.0 * k + 0.2, 2.0 * k + 1.8) for k in range(reps)]
    return SignalSeries(f"s{reps}", t, v, reps, cycles, has_intervals=True)


def test_counter_search_finds_working_thresholds_and_prefers_hysteresis():
    series = [_squat_signal(n) for n in (2, 3, 5)]
    best, results = counter_search.search(series, counter_search.grid(60, 150, 10),
                                          counter_search.grid(100, 180, 10), True, 0.5, 10.0)
    assert best["count"]["mae"] == 0.0
    assert best["low"] >= 75 and best["high"] <= 175  # dentro del recorrido real de la señal
    assert best["intervals"]["f1"] == 1.0
    zero = [r for r in results if r["count"]["mae"] == 0 and r["intervals"]["f1"] == 1.0]
    assert best["high"] - best["low"] == max(r["high"] - r["low"] for r in zero)


def test_counter_search_rejects_empty_grid():
    with pytest.raises(ValueError):
        counter_search.search([_squat_signal(1)], [100], [105], True, 0.5, 10.0)


def _frames(n: int = 40) -> list[RawFrame]:
    out = []
    for i in range(n):
        lm = {j: (0.4 + 0.001 * i, 0.2 + 0.03 * k, 0.9) for k, j in enumerate(datasets.JOINTS_EVAL)}
        lm["left_foot_index"] = (0.45, 0.6, 0.9)
        lm["left_heel"] = (0.40, 0.6, 0.9)
        out.append(RawFrame(i, i / 30, True, 640, 480, lm))
    return out


def test_cache_roundtrip_and_replay(tmp_path):
    frames = _frames()
    n = cache.write_cache(tmp_path / "v1", frames, {"source": "sintetico"})
    assert n == len(frames)
    back = cache.read_cache(tmp_path / "v1")
    assert back[5].landmarks["left_knee"] == pytest.approx(frames[5].landmarks["left_knee"], abs=1e-5)
    meta = json.loads((tmp_path / "v1" / "meta.json").read_text(encoding="utf-8"))
    assert meta["frames"] == n and "extracted_at" in meta
    out = cache.replay(back, create_analyzer("squat"))
    assert len(out) == n and out[-1].metrics.get("knee_angle") is not None


def test_penn_flip_and_error():
    frames = _frames(10)
    raw = penn_eval.raw_array(frames)
    gt = raw.copy()
    swapped = penn_eval.apply_flip(raw, np.ones(10, bool))  # izquierda <-> derecha
    vis = np.ones(gt.shape[:2], bool)
    mask = penn_eval.flip_mask(swapped, gt, vis)
    assert mask.all()
    al = penn_eval.Aligned(gt, vis, np.full(10, 100.0), 10)
    assert np.nanmax(penn_eval.position_error(penn_eval.apply_flip(swapped, mask), al)) == pytest.approx(0.0)
    sm = penn_eval.smoothed_array(frames, SignalConfig())
    assert sm.shape == raw.shape


def test_repcount_csv_and_json(tmp_path):
    (tmp_path / "annotation").mkdir()
    (tmp_path / "annotation" / "train.csv").write_text(
        "type,name,count,L1,L2,L3,L4\nsquat,a.mp4,2,10,40,45,80\npull_up,b.mp4,1,0,30,,\n", encoding="utf-8")
    (tmp_path / "test_annotations.json").write_text(json.dumps(
        [{"video": "c.mp4", "action_type": "squat", "count": 1, "cycle_bounds": [5, 50]}]), encoding="utf-8")
    (tmp_path / "a.mp4").write_bytes(b"")
    vids = {v.name: v for v in datasets.load_repcount(tmp_path)}
    assert vids["a.mp4"].cycles == [(10, 40), (45, 80)] and vids["a.mp4"].path is not None
    assert vids["b.mp4"].cycles == [(0, 30)]
    assert vids["c.mp4"].split == "test" and vids["c.mp4"].cycles == [(5, 50)]


def test_mydeadlift_labels_subjects_and_unknown(tmp_path):
    for rel in ("GB/S01_GB_001.mp4", "PB/Subject04_PB_3.mp4", "LLK/s07-llk-2.mp4", "otros/video.mp4"):
        p = tmp_path / rel
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_bytes(b"")
    ok, unknown = datasets.load_mydeadlift(tmp_path)
    got = {(v.action, v.subject, v.split) for v in ok}
    assert got == {("correct", "01", "train"), ("rounded_back", "04", "test"), ("knees_beyond_toes", "07", "test")}
    assert [p.name for p in unknown] == ["video.mp4"]


def test_mydeadlift_authors_csv_semicolon_decimal_comma(tmp_path, monkeypatch):
    import sys
    from pathlib import Path

    sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "scripts" / "calibration"))
    import evaluate_biomechanics as eb

    (tmp_path / "Extracted_keypoints.csv").write_text(
        "Split;Label;Video;Frame;Sudut_Lutut;Sudut_Pinggul;Sudut_Punggung_Vertikal\n"
        "training;GB;GB_S01_R01.mp4;1;110,34;95,5;40,1\n", encoding="utf-8")
    monkeypatch.setattr(eb, "original_dir", lambda name: tmp_path)
    got = eb._authors_angles()
    assert got == {("GB_S01_R01", 1): {"knee_angle": 110.34, "hip_angle": 95.5, "trunk_inclination": 40.1}}
    ok, _ = datasets.load_mydeadlift(_touch(tmp_path / "v", "GB_S01_R01.mp4", "LLK_S07_R11.mp4"))
    assert {(v.action, v.subject, v.split) for v in ok} == {("correct", "01", "train"),
                                                           ("knees_beyond_toes", "07", "test")}


def _touch(root, *names):
    root.mkdir(parents=True, exist_ok=True)
    for n in names:
        (root / n).write_bytes(b"")
    return root


def test_penn_zero_size_bbox_is_excluded():
    seq = datasets.PennSequence(
        "x", "squat", "side", False, Path("."), np.zeros((3, len(datasets.JOINTS_EVAL), 2)),
        np.ones((3, len(datasets.JOINTS_EVAL)), bool),
        np.array([[0, 0, 10, 20], [5, 5, 5, 5], [0, 0, 30, 10]], float), (480, 640))
    al = penn_eval.align(seq, 3)
    assert al.invalid_scale_frames == 1 and not al.visible[1].any()
    err = penn_eval.position_error(np.ones_like(al.gt), al)
    assert np.isnan(err[1]).all() and np.isfinite(err[[0, 2]]).all()


def test_repcount_squant_split_folders_and_origins(tmp_path):
    import zipfile

    ann = tmp_path / "LLSP" / "annotation"
    ann.mkdir(parents=True)
    head = ",type,name,count,L1,L2,L3,L4\n"
    (ann / "train.csv").write_text(head + "0,squat,stu1_1.mp4,1,0,30,,\n1,squant,test9.mp4,2,5,20,20,40\n"
                                   "2,push_up,stu6_44.mp4,,,,,\n", encoding="utf-8")
    (ann / "test.csv").write_text(head + "0,squat,stu2_2.mp4,0,,,,\n", encoding="utf-8")
    for split, name in (("train", "stu1_1.mp4"), ("train", "test9.mp4"), ("test", "stu2_2.mp4")):
        _touch(tmp_path / "LLSP" / "video" / split, name)
    od = tmp_path / "LLSP" / "original_data"
    od.mkdir()
    sheet = ('<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData>'
             '<row r="1"><c r="B1" t="inlineStr"><is><t>vid</t></is></c><c r="C1" t="inlineStr"><is><t>rename</t></is></c></row>'
             '<row r="2"><c r="B2" t="inlineStr"><is><t>YT1</t></is></c><c r="C2" t="inlineStr"><is><t>stu1_1</t></is></c></row>'
             '<row r="3"><c r="B3" t="inlineStr"><is><t>YT1</t></is></c><c r="C3" t="inlineStr"><is><t>stu2_2</t></is></c></row>'
             '</sheetData></worksheet>')
    with zipfile.ZipFile(od / "filename_mapping.xlsx", "w") as z:
        z.writestr("xl/worksheets/sheet1.xml", sheet)
    vids = {v.name: v for v in datasets.load_repcount(tmp_path)}
    assert all(datasets.is_repcount_squat(v.action) for v in vids.values())
    assert vids["test9.mp4"].split == "train" and vids["test9.mp4"].path.parent.name == "train"
    assert vids["stu2_2.mp4"].count == 0 and vids["stu2_2.mp4"].cycles == []
    assert vids["stu1_1.mp4"].origin == vids["stu2_2.mp4"].origin == "YT1"
    assert vids["test9.mp4"].origin is None


def test_repcount_squat_row_without_count_fails(tmp_path):
    (tmp_path / "train.csv").write_text(",type,name,count,L1,L2\n0,squat,a.mp4,,,\n", encoding="utf-8")
    with pytest.raises(ValueError, match="sentadilla"):
        datasets.load_repcount_csv(tmp_path / "train.csv", "train")


def test_zero_rep_video_with_intervals_counts_false_positives():
    s = _squat_signal(2)
    s.gt_count, s.gt_cycles_s, s.has_intervals = 0, [], True
    r = counter_search.evaluate([s], 160, 100, True, 0.5)
    assert r["intervals"]["fp"] == 2 and r["intervals"]["precision"] == 0.0
    s.has_intervals = False
    assert counter_search.evaluate([s], 160, 100, True, 0.5)["intervals"] is None
