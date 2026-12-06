"""Pruebas sin conexión de los 3 ejercicios con la configuración instalada (solo lectura).

Uso: evaluate_three_lifts.py <repo con el código> <salida.json> [<repo con datasets/ y data/>]
Fijado antes de ver resultados: sin ajustar umbrales; dos variantes (instalada y sin espera);
referencia de Penn = valles del ángulo de los puntos anotados a mano con prominencia >= 40°.
"""
import json
import sys
import time
from collections import Counter, defaultdict
from dataclasses import replace
from pathlib import Path

import numpy as np
from scipy.signal import find_peaks

sys.dont_write_bytecode = True
REPO = Path(sys.argv[1])
OUT = Path(sys.argv[2])
DATA = Path(sys.argv[3]) if len(sys.argv) > 3 else REPO
sys.path.insert(0, str(REPO / "backend"))
from core.biomechanics.filters import SmoothedPoint  # noqa: E402
from core.calibration import cache, datasets  # noqa: E402
from core.calibration.metrics import count_errors  # noqa: E402
from core.exercises.base import ExerciseConfig  # noqa: E402
from core.exercises.registry import create_analyzer  # noqa: E402

DS = DATA / "datasets"
PROC = DS / "processed"
PROM = 40.0  # prominencia de la referencia de Penn (fijada antes)
CFG = {e: ExerciseConfig.load(REPO / f"backend/core/exercises/{e}/config.yaml") for e in ("squat", "bench_press", "deadlift")}
VARIANTS = {"instalada": lambda c: c, "sin_espera": lambda c: replace(c, arm_s=0.0, start_in_rest=False)}
report = {"config": {e: {"high": c.high, "low": c.low, "arm_s": c.arm_s, "start_in_rest": c.start_in_rest,
                         "rules": {r.id: r.threshold for r in c.rules}} for e, c in CFG.items()}}


def run_cached(ex, cfg, d):
    an = create_analyzer(ex, cfg)
    cache.replay(cache.read_cache(d), an)
    return an


def rule_stats(reps):
    st = Counter()
    per_rule = defaultdict(Counter)
    fb = Counter()
    any_fail = 0
    for r in reps:
        fail = False
        for x in r["rules"]:
            st[x["status"]] += 1
            per_rule[x["rule_id"]][x["status"]] += 1
            if x["status"] == "no_cumple":
                fail = True
                fb[x["message"]] += 1
        any_fail += fail
    return {"reps": len(reps), "estados": dict(st), "por_regla": {k: dict(v) for k, v in per_rule.items()},
            "reps_con_algun_no_cumple": any_fail, "mensajes_no_cumple": dict(fb.most_common(8))}


def summarize(name, preds, gts):
    e = count_errors(preds, gts)
    return {**{k: round(v, 3) if isinstance(v, float) else v for k, v in e.items()},
            "contadas": int(sum(preds)), "reales": int(sum(gts)), "con_0": int(sum(p == 0 for p in preds))}


t0 = time.time()
# ---------------------------------------------------------------- 1. RepCount A (sentadilla)
ann = {f"{v.split}_{v.path.stem}": v for v in datasets.load_repcount(DS / "external/repcount_a/original")
       if v.path and datasets.is_repcount_squat(v.action)}
rc = {}
for vname, fn in VARIANTS.items():
    rows, reps_all = [], []
    for d in sorted((PROC / "repcount_a/landmarks").glob("*")):
        a = ann.get(d.name)
        if a is None or not (d / "raw_landmarks.jsonl").exists():
            continue
        an = run_cached("squat", fn(CFG["squat"]), d)
        rows.append((a.split, len(an.rep_results), a.count))
        reps_all += an.rep_results
    rc[vname] = {sp: summarize(sp, [p for s, p, g in rows if s in sel], [g for s, p, g in rows if s in sel])
                 for sp, sel in (("todos", {"train", "valid", "test"}), ("prueba", {"test"}))}
    rc[vname]["retroalimentacion"] = rule_stats(reps_all)
report["repcount_a_sentadilla"] = rc
print("RepCount listo", round(time.time() - t0))


# ---------------------------------------------------------------- 2. Penn Action (sentadilla y press)
def gt_angle(seq, joint):
    tri = {"knee": ("hip", "knee", "ankle"), "elbow": ("shoulder", "elbow", "wrist")}[joint]
    J = list(datasets.JOINTS_EVAL)
    best = None
    for side in ("left", "right"):
        idx = [J.index(f"{side}_{j}") for j in tri]
        vis = seq.visible[:, idx].all(axis=1)
        if best is None or vis.sum() > best[0]:
            a, b, c = (seq.xy[:, i] for i in idx)
            u, v = a - b, c - b
            cos = (u * v).sum(1) / (np.linalg.norm(u, axis=1) * np.linalg.norm(v, axis=1) + 1e-9)
            ang = np.degrees(np.arccos(np.clip(cos, -1, 1)))
            ang[~vis] = np.nan
            best = (vis.sum(), ang)
    return best[1]


def gt_count(ang):
    v = ang[~np.isnan(ang)]
    if v.size < 10:
        return None
    return len(find_peaks(-v, prominence=PROM)[0])


penn_root = DS / "external/penn_action/original/Penn_Action"
penn = {}
for ex, joint in (("squat", "knee"), ("bench_press", "elbow")):
    penn[ex] = {}
    dirs = []
    for d in sorted((PROC / "penn_action/landmarks").glob("*")):
        m = json.loads((d / "meta.json").read_text(encoding="utf-8"))
        if m.get("action") == ex and (d / "raw_landmarks.jsonl").exists():
            seq = datasets.load_penn_sequence(penn_root, d.name)
            g = gt_count(gt_angle(seq, joint))
            if g is not None:
                dirs.append((d, g, m.get("view", "?")))
    for vname, fn in VARIANTS.items():
        rows, reps_all = [], []
        for d, g, view in dirs:
            an = run_cached(ex, fn(CFG[ex]), d)
            rows.append((view, len(an.rep_results), g))
            reps_all += an.rep_results
        res = {"todas": summarize("todas", [p for _, p, _ in rows], [g for *_, g in rows])}
        for view in sorted({v for v, *_ in rows}):
            sel = [(p, g) for v, p, g in rows if v == view]
            res[f"vista_{view}"] = summarize(view, [p for p, _ in sel], [g for _, g in sel])
        res["retroalimentacion"] = rule_stats(reps_all)
        res["referencia_reales_distribucion"] = dict(Counter(g for *_, g in rows))
        penn[ex][vname] = res
    print("Penn", ex, len(dirs), round(time.time() - t0))
report["penn_action"] = penn

# ---------------------------------------------------------------- 3. MyDeadlift
md = {}
dirs = []
for d in sorted((PROC / "mydeadlift/landmarks").glob("*")):
    if (d / "raw_landmarks.jsonl").exists():
        m = json.loads((d / "meta.json").read_text(encoding="utf-8"))
        dirs.append((d, m.get("label", "?"), m.get("split", "?")))
for vname, fn in VARIANTS.items():
    rows = []
    by_label = defaultdict(list)
    for d, label, split in dirs:
        an = run_cached("deadlift", fn(CFG["deadlift"]), d)
        rows.append((label, split, len(an.rep_results)))
        by_label[label] += an.rep_results
    res = {"todos": summarize("todos", [p for *_, p in rows], [1] * len(rows)),
           "prueba (sujetos 04 y 07)": summarize("test", [p for _, s, p in rows if s == "test"],
                                                 [1 for _, s, _ in rows if s == "test"])}
    for label in sorted(by_label):
        sel = [p for lab, _, p in rows if lab == label]
        res[f"etiqueta_{label}"] = {**summarize(label, sel, [1] * len(sel)), "retroalimentacion": rule_stats(by_label[label])}
    md[vname] = res
report["mydeadlift"] = md
print("MyDeadlift listo", round(time.time() - t0))

# ---------------------------------------------------------------- 4. Grabaciones propias (sentadilla, lateral)
import sqlite3  # noqa: E402

LAT = ["d8a91d77", "9590b2f7", "1b4aea4e", "181451f3", "1b8593b3", "76f7c38c", "8eebca8d", "4c34342f",
       "34445d60", "5550a6b3", "a81b8633", "76dbbf4a", "a83b64d3", "f090d4d0", "c3d28088", "c57a1d42",
       "f429f10f", "b11e12f2"]
con = sqlite3.connect(f"file:{(DATA / 'data/pruebas_etapa6.db').as_posix()}?mode=ro", uri=True)
rec = {sid[:8]: r for sid, r in con.execute("select id, recording_path from training_sessions")}
own_rows, own_reps = [], []
for s in LAT:
    frames = []
    for line in (DS / rec[s]).read_text(encoding="utf-8").splitlines():
        if line.strip():
            dd = json.loads(line)
            w, h = dd["image"]["w"], dd["image"]["h"]
            frames.append((float(dd["t"]), {} if not dd.get("detected") else
                           {n: SmoothedPoint(v[0] * w, v[1] * h, v[2], bool(v[3])) for n, v in dd["landmarks"].items()}))
    an = create_analyzer("squat", CFG["squat"])
    for t, p in frames:
        an.process(p, t)
    an.flush()
    own_rows.append((s, len(an.rep_results)))
    own_reps += an.rep_results
report["redmi_sentadilla_propias"] = {"por_sesion": dict(own_rows),
                                       **summarize("propias", [p for _, p in own_rows], [5] * len(own_rows)),
                                       "retroalimentacion": rule_stats(own_reps)}
OUT.write_text(json.dumps(report, indent=1, ensure_ascii=False, default=float), encoding="utf-8")
print("listo", round(time.time() - t0), "s ->", OUT)
