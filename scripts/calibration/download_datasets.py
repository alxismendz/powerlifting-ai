"""Descarga los datasets públicos de la etapa 7 según ``datasets/external/manifest.json``.

* Guarda los archivos originales en ``datasets/external/<nombre>/original/``
  sin modificarlos (los comprimidos se extraen al lado, el archivo se conserva).
* Escribe ``datasets/external/<nombre>/DOWNLOAD.json`` con la URL, la fecha,
  el tamaño y el SHA-256 de cada archivo, para que la descarga sea verificable.
* No descarga nada que requiera registro o aceptación de términos: en ese
  caso muestra las instrucciones manuales (RepCount).
* Nunca desactiva la verificación TLS. Si Python no reconoce la cadena de
  certificados (habitual en Windows), reintenta con ``curl``, que usa el
  almacén de certificados del sistema.
* Termina con código 1 si algún dataset falló.

Uso::

    python scripts/calibration/download_datasets.py --list
    python scripts/calibration/download_datasets.py penn_action mydeadlift
    python scripts/calibration/download_datasets.py repcount_a   # comprueba la copia manual
"""
from __future__ import annotations

import argparse
import hashlib
import json
import shutil
import ssl
import subprocess
import sys
import tarfile
import urllib.error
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
        try:
            with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=120) as r, \
                    tmp.open("wb") as f:
                total, done = int(r.headers.get("Content-Length") or 0), 0
                while chunk := r.read(1 << 20):
                    f.write(chunk)
                    done += len(chunk)
                    if total:
                        print(f"\r  {done / 1e6:8.1f} / {total / 1e6:.1f} MB", end="", flush=True)
            print()
        except urllib.error.URLError as exc:
            if not isinstance(exc.reason, ssl.SSLError):
                raise
            _curl(url, tmp, exc)
        tmp.replace(dest)
    h = hashlib.sha256()
    with dest.open("rb") as f:
        while chunk := f.read(1 << 20):
            h.update(chunk)
    return {"url": url, "file": dest.relative_to(EXTERNAL).as_posix(), "bytes": dest.stat().st_size, "sha256": h.hexdigest()}


def _curl(url: str, tmp: Path, exc: Exception) -> None:
    """Python no siempre usa el almacén de certificados del sistema (p. ej. en
    Windows). curl sí lo usa y mantiene la verificación TLS activa: nunca se
    desactiva la verificación."""
    curl = shutil.which("curl.exe") or shutil.which("curl")
    if curl is None:
        raise RuntimeError(f"Fallo TLS ({exc}) y no hay curl para reintentar con los certificados del sistema")
    print(f"  fallo TLS en Python ({exc.__class__.__name__}); reintento con {curl} (verificación activa)")
    subprocess.run([curl, "-fL", "--retry", "3", "-o", str(tmp), url], check=True)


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


def _mendeley_files(ds: str, version: int, folder: str = "root", prefix: str = "") -> list[tuple[str, str]]:
    """(ruta relativa, URL) de todos los archivos, recorriendo subcarpetas."""
    api = "https://data.mendeley.com/public-api/datasets"
    out = []
    for f in _get_json(f"{api}/{ds}/files?folder_id={folder}&version={version}"):
        url = (f.get("content_details") or {}).get("download_url")
        if url:
            out.append((prefix + Path(f["filename"]).name, url))
    try:
        folders = _get_json(f"{api}/{ds}/folders/{version}")
    except urllib.error.HTTPError:
        folders = []
    for d in folders:
        if (d.get("parent_id") or "root") == folder and d.get("id") != folder:
            out.extend(_mendeley_files(ds, version, d["id"], f"{prefix}{d.get('name', d['id'])}/"))
    return out


def _mendeley(spec: dict, out: Path) -> list[dict]:
    files = _mendeley_files(spec["id"], spec["version"])
    print(f"  la API lista {len(files)} archivo(s)")
    recs = []
    for rel, url in files:
        recs.append(_download(url, out / rel))
        if rel.lower().endswith((".zip", ".tar", ".tar.gz", ".tgz")):
            _extract(out / rel, out)
    if not any(Path(r["file"]).suffix.lower() in {".mp4", ".mov", ".avi", ".zip"} for r in recs):
        # Equivale al botón "Download All" de la página.
        zip_url = f"https://data.mendeley.com/public-api/zip/{spec['id']}/download/{spec['version']}"
        print("  la API no listó videos; se prueba el comprimido completo ('Download All')")
        recs.append(_download(zip_url, out / f"{spec['id']}_v{spec['version']}.zip"))
        _extract(out / f"{spec['id']}_v{spec['version']}.zip", out)
    return recs


def _manual(spec: dict, out: Path) -> list[dict]:
    out.mkdir(parents=True, exist_ok=True)
    present = [p for p in out.rglob("*") if p.is_file()]
    if not present:
        raise RuntimeError(f"Descarga manual necesaria: {spec['instrucciones']}. Extraiga el contenido en {out}")
    print(f"  {len(present)} archivo(s) colocados a mano en {out}")
    recs = []
    for p in present:
        if p.suffix.lower() not in {".csv", ".json", ".zip", ".tar", ".gz"}:
            continue
        h = hashlib.sha256()
        with p.open("rb") as f:
            while chunk := f.read(1 << 20):
                h.update(chunk)
        recs.append({"url": spec.get("url", "manual"), "file": p.relative_to(EXTERNAL).as_posix(),
                     "bytes": p.stat().st_size, "sha256": h.hexdigest()})
    return recs


def main() -> None:
    manifest = json.loads((EXTERNAL / "manifest.json").read_text(encoding="utf-8"))["datasets"]
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("names", nargs="*", help=", ".join(manifest))
    ap.add_argument("--list", action="store_true")
    a = ap.parse_args()
    if a.list or not a.names:
        for k, d in manifest.items():
            print(f"{k:12s} {d['nombre']}\n{'':12s} licencia: {d['licencia']}\n")
        return
    unknown = [n for n in a.names if n not in manifest]
    if unknown:
        ap.error(f"datasets desconocidos: {unknown}; disponibles: {list(manifest)}")
    failed: list[str] = []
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
            elif spec["tipo"] == "manual":
                recs = _manual(spec, out)
            else:
                raise RuntimeError(f"Tipo de descarga desconocido: {spec['tipo']}")
        except Exception as exc:  # noqa: BLE001 - se informa y se sigue con el siguiente
            print(f"  ERROR: {exc}\n  Descarga manual: {d['pagina']}")
            failed.append(name)
            continue
        log_path = EXTERNAL / name / "DOWNLOAD.json"
        if log_path.exists():  # se conserva el registro anterior
            log_path.replace(log_path.with_name(f"DOWNLOAD.{datetime.now(timezone.utc):%Y%m%dT%H%M%S}.json"))
        log = {"dataset": name, "page": d["pagina"], "license": d["licencia"],
               "downloaded_at": datetime.now(timezone.utc).isoformat(timespec="seconds"), "files": recs}
        (EXTERNAL / name / "DOWNLOAD.json").write_text(json.dumps(log, indent=2, ensure_ascii=False), encoding="utf-8")
        print(f"  {len(recs)} archivo(s); registro en {EXTERNAL / name / 'DOWNLOAD.json'}")
    if failed:
        print(f"FALLARON: {failed}")
        sys.exit(1)


if __name__ == "__main__":
    main()
