"""Descarga los datasets públicos de la etapa 7 según ``datasets/external/manifest.json``.

* Guarda los archivos originales en ``datasets/external/<nombre>/original/``
  sin modificarlos (los comprimidos se extraen al lado, el archivo se conserva).
* Escribe ``datasets/external/<nombre>/DOWNLOAD.json`` con la URL, la fecha,
  el tamaño y el SHA-256 de cada archivo, para que la descarga sea verificable.
* No descarga nada que requiera registro o aceptación de términos: en ese
  caso muestra las instrucciones manuales.

Uso::

    python scripts/calibration/download_datasets.py --list
    python scripts/calibration/download_datasets.py penn_action mydeadlift
    python scripts/calibration/download_datasets.py repcount_a --max-videos 200
"""
from __future__ import annotations

import argparse
import hashlib
import json
import tarfile
import urllib.parse
import urllib.request
import zipfile
from datetime import datetime, timezone
from pathlib import Path

from _common import EXTERNAL

UA = {"User-Agent": "powerlifting-ai-dataset-downloader/1.0"}


def _get_json(url: str):
    with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=60) as r:
        return json.loads(r.read().decode("utf-8"))


def _download(url: str, dest: Path) -> dict:
    dest.parent.mkdir(parents=True, exist_ok=True)
    if dest.exists():
        print(f"  ya existe: {dest.name}")
    else:
        tmp = dest.with_suffix(dest.suffix + ".part")
        print(f"  descargando {url}")
        with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=120) as r, tmp.open("wb") as f:
            total, done = int(r.headers.get("Content-Length") or 0), 0
            while chunk := r.read(1 << 20):
                f.write(chunk)
                done += len(chunk)
                if total:
                    print(f"\r  {done / 1e6:8.1f} / {total / 1e6:.1f} MB", end="", flush=True)
        print()
        tmp.replace(dest)
    h = hashlib.sha256()
    with dest.open("rb") as f:
        while chunk := f.read(1 << 20):
            h.update(chunk)
    return {"url": url, "file": str(dest.relative_to(EXTERNAL)), "bytes": dest.stat().st_size, "sha256": h.hexdigest()}


def _extract(archive: Path, into: Path) -> None:
    marker = into / f".extracted_{archive.name}"
    if marker.exists():
        return
    print(f"  extrayendo {archive.name}")
    if archive.suffix == ".zip":
        with zipfile.ZipFile(archive) as z:
            for m in z.namelist():  # sin rutas absolutas ni '..'
                if m.startswith("/") or ".." in Path(m).parts:
                    raise ValueError(f"Ruta insegura en el comprimido: {m}")
            z.extractall(into)
    else:
        with tarfile.open(archive) as t:
            t.extractall(into, filter="data")
    marker.touch()


def _url(spec: dict, out: Path) -> list[dict]:
    rec = _download(spec["url"], out / spec["archivo"])
    _extract(out / spec["archivo"], out)
    return [rec]


def _mendeley(spec: dict, out: Path) -> list[dict]:
    api = f"https://data.mendeley.com/public-api/datasets/{spec['id']}/files?folder_id=root&version={spec['version']}"
    recs = []
    for f in _get_json(api):
        url = (f.get("content_details") or {}).get("download_url")
        if not url:
            continue
        name = Path(f["filename"]).name
        recs.append(_download(url, out / name))
        if name.lower().endswith((".zip", ".tar", ".tar.gz", ".tgz")):
            _extract(out / name, out)
    if not recs:
        raise RuntimeError("La API de Mendeley no devolvió archivos; use 'Download All' en la página del dataset.")
    return recs


def _huggingface(spec: dict, out: Path, max_videos: int | None) -> list[dict]:
    repo = spec["repo"]
    tree = _get_json(f"https://huggingface.co/api/datasets/{repo}/tree/main?recursive=1")
    files = [t["path"] for t in tree if t.get("type") == "file"]
    base = f"https://huggingface.co/datasets/{repo}/resolve/main/"
    recs = []
    for p in files:  # primero las anotaciones
        if p.endswith(".json") or p.endswith(".csv") or p.lower().endswith("readme.md"):
            recs.append(_download(base + urllib.parse.quote(p), out / p))
    wanted: list[str] = []
    for p in files:
        if not p.endswith(".json"):
            continue
        data = json.loads((out / p).read_text(encoding="utf-8"))
        items = data if isinstance(data, list) else data.get("annotations", [])
        split_dir = Path(p).name.split("_")[0]
        for d in items:
            if spec["filtro_accion"] in str(d.get("action_type", "")).lower():
                cand = [f for f in files if Path(f).name == d["video"] and Path(f).parts[0] == split_dir]
                wanted.extend(cand or [f for f in files if Path(f).name == d["video"]][:1])
    wanted = sorted(set(wanted))[:max_videos] if max_videos else sorted(set(wanted))
    print(f"  videos de '{spec['filtro_accion']}': {len(wanted)}")
    for p in wanted:
        recs.append(_download(base + urllib.parse.quote(p), out / p))
    return recs


def main() -> None:
    manifest = json.loads((EXTERNAL / "manifest.json").read_text(encoding="utf-8"))["datasets"]
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("names", nargs="*", help=", ".join(manifest))
    ap.add_argument("--list", action="store_true")
    ap.add_argument("--max-videos", type=int, help="límite de videos (solo repcount_a)")
    a = ap.parse_args()
    if a.list or not a.names:
        for k, d in manifest.items():
            print(f"{k:12s} {d['nombre']}\n{'':12s} licencia: {d['licencia']}\n")
        return
    unknown = [n for n in a.names if n not in manifest]
    if unknown:
        ap.error(f"datasets desconocidos: {unknown}; disponibles: {list(manifest)}")
    for name in a.names:
        d = manifest[name]
        out = EXTERNAL / name / "original"
        print(f"[{name}] {d['nombre']} — licencia: {d['licencia']}")
        spec = d["descarga"]
        try:
            if spec["tipo"] == "url":
                recs = _url(spec, out)
            elif spec["tipo"] == "mendeley":
                recs = _mendeley(spec, out)
            else:
                recs = _huggingface(spec, out, a.max_videos)
        except Exception as exc:  # noqa: BLE001 - se informa y se sigue con el siguiente
            print(f"  ERROR: {exc}\n  Descarga manual: {d['pagina']}")
            continue
        log = {"dataset": name, "page": d["pagina"], "license": d["licencia"],
               "downloaded_at": datetime.now(timezone.utc).isoformat(timespec="seconds"), "files": recs}
        (EXTERNAL / name / "DOWNLOAD.json").write_text(json.dumps(log, indent=2, ensure_ascii=False), encoding="utf-8")
        print(f"  {len(recs)} archivo(s); registro en {EXTERNAL / name / 'DOWNLOAD.json'}")


if __name__ == "__main__":
    main()
