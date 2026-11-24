"""Descarga los modelos preentrenados de estimación de pose a ``models/pose/``.

Uso (desde la raíz del proyecto, con el entorno virtual activado)::

    python scripts/download_models.py              # MediaPipe full (por defecto)
    python scripts/download_models.py --all        # lite, full y heavy
    python scripts/download_models.py --yolo       # además, YOLO11n-pose (opcional, GPU)

Los modelos no se suben a git (pesan varios MB); cada integrante del equipo
o servidor los descarga con este script. ``models/registry.yaml`` documenta
versión, origen y licencia de cada uno.
"""
from __future__ import annotations

import argparse
import hashlib
import sys
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DEST = ROOT / "models" / "pose"

MP_BASE = "https://storage.googleapis.com/mediapipe-models/pose_landmarker"
MODELS = {
    "lite": (f"{MP_BASE}/pose_landmarker_lite/float16/latest/pose_landmarker_lite.task", None),
    "full": (f"{MP_BASE}/pose_landmarker_full/float16/latest/pose_landmarker_full.task", None),
    "heavy": (f"{MP_BASE}/pose_landmarker_heavy/float16/latest/pose_landmarker_heavy.task", None),
    "yolo": (
        "https://github.com/ultralytics/assets/releases/download/v8.3.0/yolo11n-pose.pt",
        "869e83fcdffdc7371fa4e34cd8e51c838cc729571d1635e5141e3075e9319dc0",
    ),
}


def sha256(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def download(name: str) -> None:
    url, expected = MODELS[name]
    target = DEST / url.rsplit("/", 1)[-1]
    if target.exists():
        print(f"[ok] {target.name} ya existe ({target.stat().st_size / 1e6:.1f} MB)")
        return
    DEST.mkdir(parents=True, exist_ok=True)
    print(f"[..] Descargando {target.name} ...")
    tmp = target.with_suffix(target.suffix + ".part")
    urllib.request.urlretrieve(url, tmp)
    digest = sha256(tmp)
    if expected and digest != expected:
        tmp.unlink()
        sys.exit(f"[error] Suma SHA-256 inesperada para {target.name}")
    tmp.rename(target)
    print(f"[ok] {target.name} ({target.stat().st_size / 1e6:.1f} MB) sha256={digest}")


def main() -> None:
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--all", action="store_true", help="Descargar MediaPipe lite, full y heavy")
    p.add_argument("--yolo", action="store_true", help="Descargar también YOLO11n-pose")
    a = p.parse_args()
    names = ["lite", "full", "heavy"] if a.all else ["full"]
    if a.yolo:
        names.append("yolo")
    for n in names:
        download(n)


if __name__ == "__main__":
    main()
