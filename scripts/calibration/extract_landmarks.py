"""Ejecuta MediaPipe una vez por video/secuencia y guarda los puntos crudos.

Salida: ``datasets/processed/<dataset>/landmarks/<elemento>/raw_landmarks.jsonl``
y ``meta.json`` (fuente, modelo, tiempo medio de inferencia). Los demás
scripts reutilizan esta caché, así que el modelo no se vuelve a ejecutar al
probar otros parámetros. Si la caché ya existe, se omite (``--force`` rehace).

Uso::

    python scripts/calibration/extract_landmarks.py penn_action
    python scripts/calibration/extract_landmarks.py repcount_a
    python scripts/calibration/extract_landmarks.py mydeadlift
"""
from __future__ import annotations

import argparse
import time
from dataclasses import asdict

import cv2
from _common import cache_dir, mediapipe_estimator, original_dir

from core.calibration import cache, datasets
from core.offline import iter_video
from core.vision.frame_decoder import prepare_frame


def _penn_frames(seq: datasets.PennSequence, fps: float):
    for i, p in enumerate(seq.frame_paths()):
        bgr = cv2.imread(str(p))
        # Sin redimensionar: las anotaciones están en píxeles de la imagen original.
        yield i, int(round(i * 1000 / fps)), prepare_frame(bgr, 0, False, max_side=10_000)


class _Timed:
    """Envuelve el estimador para medir el tiempo medio de inferencia."""

    def __init__(self, est):
        self.est, self.total, self.n = est, 0.0, 0

    def estimate(self, rgb, ts):
        t0 = time.perf_counter()
        r = self.est.estimate(rgb, ts)
        self.total += (time.perf_counter() - t0) * 1000
        self.n += 1
        return r


def _run(items, dataset: str, force: bool, max_side: int) -> None:
    done = skipped = 0
    for key, frames_fn, meta in items:
        out = cache_dir(dataset, key)
        if (out / "raw_landmarks.jsonl").exists() and not force:
            skipped += 1
            continue
        est = mediapipe_estimator()  # nuevo por elemento: el modo VIDEO guarda estado
        timed = _Timed(est)
        try:
            frames = list(cache.extract(frames_fn(), timed))
        finally:
            est.close()
        ms = round(timed.total / timed.n, 2) if timed.n else None
        cache.write_cache(out, frames, {**meta, "dataset": dataset, "model": asdict(est.info),
                                        "max_side": max_side, "mean_inference_ms": ms})
        done += 1
        print(f"  {key}: {len(frames)} fotogramas, {ms} ms/fotograma")
    print(f"{dataset}: {done} procesados, {skipped} ya estaban en caché")


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("dataset", choices=["penn_action", "repcount_a", "mydeadlift"])
    ap.add_argument("--force", action="store_true")
    ap.add_argument("--max-side", type=int, default=960, help="igual que el streaming (solo videos)")
    ap.add_argument("--penn-fps", type=float, default=30.0,
                    help="Penn Action publica fotogramas, no la frecuencia; se asume 30 fps")
    ap.add_argument("--limit", type=int, help="procesar solo los primeros N elementos")
    a = ap.parse_args()
    root = original_dir(a.dataset)
    if not root.exists():
        raise SystemExit(f"No existe {root}. Ejecute antes download_datasets.py {a.dataset}")

    if a.dataset == "penn_action":
        base = next((p.parent for p in root.rglob("labels") if p.is_dir()), None)
        if base is None:
            raise SystemExit("No se encontró la carpeta 'labels' de Penn Action")
        seqs = list(datasets.iter_penn(base, set(datasets.PENN_ACTIONS)))
        found = {s.action for s in seqs}
        missing = set(datasets.PENN_ACTIONS) - found
        if missing:  # una clase esperada sin secuencias es un error, no un resultado
            raise SystemExit(f"Penn Action: sin secuencias para {sorted(missing)}; revise las etiquetas 'action'")
        print({k: sum(s.action == k for s in seqs) for k in sorted(found)})
        seqs = seqs[: a.limit]
        items = [(s.seq_id, (lambda s=s: _penn_frames(s, a.penn_fps)),
                  {"source": str(s.frames_dir), "action": s.action, "view": s.view, "fps_assumed": a.penn_fps})
                 for s in seqs]
    elif a.dataset == "repcount_a":
        allv = [v for v in datasets.load_repcount(root) if datasets.is_repcount_squat(v.action)]
        missing = [v.name for v in allv if v.path is None]
        if missing:
            print(f"AVISO: {len(missing)} filas de sentadilla sin video, p. ej. {missing[:3]}")
        vids = [v for v in allv if v.path][: a.limit]
        print({sp: sum(v.split == sp for v in vids) for sp in ("train", "valid", "test")})
        items = [(f"{v.split}_{v.path.stem}", (lambda v=v: iter_video(v.path, 0, a.max_side)),
                  {"source": str(v.path.relative_to(root)), "split": v.split, "count": v.count,
                   "label": v.action, "origin": v.origin}) for v in vids]
    else:
        vids, unknown = datasets.load_mydeadlift(root)
        if unknown:
            print(f"AVISO: {len(unknown)} videos sin etiqueta o sujeto reconocible (no se procesan), p. ej. {unknown[:3]}")
        items = [(v.path.stem, (lambda v=v: iter_video(v.path, 0, a.max_side)),
                  {"source": str(v.path), "label": v.action, "subject": v.subject, "split": v.split})
                 for v in vids[: a.limit]]
    print(f"{a.dataset}: {len(items)} elementos")
    _run(items, a.dataset, a.force, a.max_side)


if __name__ == "__main__":
    main()
