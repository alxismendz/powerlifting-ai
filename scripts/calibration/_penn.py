"""Carga de Penn Action + caché para evaluate_pose.py y calibrate_filters.py."""
from __future__ import annotations

import json

from _common import PROCESSED, original_dir

from core.calibration import cache, datasets


def load_pairs():
    """[(secuencia, fotogramas crudos, meta)] para las secuencias con caché."""
    root = original_dir("penn_action")
    base = next((p.parent for p in root.rglob("labels") if p.is_dir()), None)
    if base is None:
        raise SystemExit("No se encontró Penn Action. Ejecute download_datasets.py penn_action")
    out = []
    for d in sorted((PROCESSED / "penn_action" / "landmarks").glob("*")):
        if not (d / "raw_landmarks.jsonl").exists():
            continue
        seq = datasets.load_penn_sequence(base, d.name)
        meta = json.loads((d / "meta.json").read_text(encoding="utf-8"))
        out.append((seq, cache.read_cache(d), meta))
    if not out:
        raise SystemExit("No hay caché de Penn Action. Ejecute extract_landmarks.py penn_action")
    return out
