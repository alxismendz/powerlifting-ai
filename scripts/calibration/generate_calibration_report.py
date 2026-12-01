"""Reúne los informes JSON de ``datasets/reports/`` en un resumen Markdown.

Uso::

    python scripts/calibration/generate_calibration_report.py
"""
from __future__ import annotations

import json
from datetime import date

from _common import EXTERNAL, REPORTS


def _load(name: str):
    p = REPORTS / f"{name}.json"
    return json.loads(p.read_text(encoding="utf-8")) if p.exists() else None


def _fmt(v, nd=3):
    return "—" if v is None else (f"{v:.{nd}f}" if isinstance(v, float) else str(v))


def main() -> None:
    lines = [f"# Informe de calibración ({date.today().isoformat()})", "",
             "Generado por `scripts/calibration/generate_calibration_report.py` a partir de los JSON de esta carpeta.",
             "Los valores son experimentales: dependen de datasets públicos que no son de competición IPF.", ""]
    lines += ["## Datasets descargados", "", "| Dataset | Fecha | Archivos | Licencia |", "| --- | --- | --- | --- |"]
    for d in sorted(EXTERNAL.glob("*/DOWNLOAD.json")):
        j = json.loads(d.read_text(encoding="utf-8"))
        lines.append(f"| {j['dataset']} | {j['downloaded_at'][:10]} | {len(j['files'])} | {j['license']} |")
    lines.append("")

    pose = _load("pose_penn_action")
    if pose:
        lines += ["## Modelo de pose frente a Penn Action", "",
                  "| Grupo | Sec. | Detección | PCK@0,2 | PCK@0,2 filtrado | Rodilla MAE ° | Cadera MAE ° | Codo MAE ° | ms |",
                  "| --- | --- | --- | --- | --- | --- | --- | --- | --- |"]
        for k, g in pose["groups"].items():
            a = g["angle_error_deg"]
            lines.append(f"| {k} | {g['sequences']} | {_fmt(g['detection_rate'])} | {_fmt(g['pck']['raw_flip_0.2'])} | "
                         f"{_fmt(g['pck']['filtered_flip_0.2'])} | {_fmt(a.get('knee_filtered', {}).get('mae'), 1)} | "
                         f"{_fmt(a.get('hip_filtered', {}).get('mae'), 1)} | {_fmt(a.get('elbow_filtered', {}).get('mae'), 1)} | "
                         f"{_fmt(g['mean_inference_ms'], 1)} |")
        lines += [""] + [f"- {n}" for n in pose["notes"]] + [""]

    filt = _load("filters_penn_action")
    if filt:
        lines += ["## Filtro One Euro", "",
                  f"Actual: min_cutoff={filt['current']['min_cutoff']}, beta={filt['current']['beta']}. "
                  f"Fotogramas excluidos por cuadro de tamaño 0: {filt.get('excluded_zero_bbox_frames')}.", ""]
        for gname, g in filt["groups"].items():
            if "test" not in g:
                lines += [f"**{gname}:** {g.get('error')}", ""]
                continue
            sel, r = g["selected_on_train"], g["test_error_reduction"]
            lines += [f"**{gname}** (entrenamiento {g['train_sequences']}, prueba {g['test_sequences']}): "
                      f"elegido min_cutoff={sel['min_cutoff']}, beta={sel['beta']}.", "",
                      "| Prueba | Error | Temblor | Retraso (fot.) | PCK@0,1 |", "| --- | --- | --- | --- | --- |"]
            for k, v in g["test"].items():
                lines.append(f"| {k} | {_fmt(v['error'], 4)} | {_fmt(v['jitter'], 4)} | {_fmt(v['lag_frames'], 1)} | "
                             f"{_fmt(v['pck@0.1'])} |")
            failed = [k for k, ok in g["checks"].items() if not ok]
            lines += ["", f"Mejora del error: {r['mean']} ({r['relative']:.1%}), IC 95 % {r['ci95']}. "
                          f"¿Cambiar? {'sí' if g['recommend_change'] else 'no'}"
                          + (f" (no cumple: {', '.join(failed)})." if failed else "."), ""]
        lines += [f"- {n}" for n in filt["notes"]] + [""]

    for ex in ("squat", "deadlift"):
        c = _load(f"counter_{ex}")
        if not c:
            continue
        lines += [f"## Contador: {ex} ({c['dataset']})", "",
                  f"Señal `{c['signal']}`; videos: calibración {c['videos']['calibration']}, prueba {c['videos']['test']}. "
                  f"Elegido high={c['selected']['high']}, low={c['selected']['low']} (antes {c['previous']}).", "",
                  "| Conjunto | MAE | MAE normalizado | OBO | Exacto | Precisión | Exhaustividad | F1 |",
                  "| --- | --- | --- | --- | --- | --- | --- | --- |"]
        rows = [(k, c[k]) for k in ("calibration", "test")]
        if c.get("test_without_shared_origin"):
            rows.append(("test sin origen compartido", c["test_without_shared_origin"]))
        if c.get("baseline_constant_median"):
            b = c["baseline_constant_median"]
            rows.append((f"referencia: siempre {b['prediction']}", {"count": b["test"], "intervals": None}))
        for k, block in rows:
            m, i = block["count"], block["intervals"] or {}
            lines.append(f"| {k} | {_fmt(m['mae'])} | {_fmt(m['mae_normalized'])} | {_fmt(m['obo'])} | {_fmt(m['exact'])} | "
                         f"{_fmt(i.get('precision'))} | {_fmt(i.get('recall'))} | {_fmt(i.get('f1'))} |")
        lines.append("")
    lines += ["## Contador: bench_press", "", "Sin dataset público con repeticiones anotadas: no calibrado.", ""]

    bio = _load("biomechanics_mydeadlift")
    if bio:
        lines += ["## Variables del peso muerto (MyDeadlift)", ""]
        cons = bio["angle_consistency_vs_authors"]
        if isinstance(cons, dict):
            lines += ["| Variable | Fotogramas | MAE ° | Sesgo ° | r |", "| --- | --- | --- | --- | --- |"]
            lines += [f"| {k} | {v['frames']} | {v['mae_deg']} | {v['bias_deg']} | {v['pearson_r']} |"
                      for k, v in cons.items() if isinstance(v, dict) and "frames" in v]
            lines.append(f"\nDesfase de fotogramas elegido: {cons.get('frame_offset')} ({cons.get('mae_by_offset')}).")
        else:
            lines.append(str(cons))
        lines += ["", "| Error:descriptor | AUC calibración | AUC prueba | Sens. prueba | Espec. prueba |",
                  "| --- | --- | --- | --- | --- |"]
        for k, v in bio["discrimination"].items():
            th = v.get("threshold_from_calibration", {})
            lines.append(f"| {k} | {_fmt(v['auc_calibration'])} | {_fmt(v['auc_test'])} | "
                         f"{_fmt(th.get('test_sensitivity'))} | {_fmt(th.get('test_specificity'))} |")
        lines += [""] + [f"- {n}" for n in bio["notes"]] + [""]

    out = REPORTS / "calibration_report.md"
    out.write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(f"Resumen: {out}")


if __name__ == "__main__":
    main()
