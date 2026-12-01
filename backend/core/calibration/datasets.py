"""Lectores de los datasets públicos usados en la calibración.

Solo leen los archivos originales (``datasets/external/<nombre>/original``);
nunca los modifican. Cada lector devuelve estructuras simples y declara qué
anota realmente el dataset, para no atribuirle etiquetas que no tiene.
"""
from __future__ import annotations

import csv
import json
import re
from collections.abc import Iterator
from dataclasses import dataclass, field
from pathlib import Path

import numpy as np

VIDEO_EXT = {".mp4", ".avi", ".mov", ".mkv", ".webm", ".m4v"}

# --------------------------------------------------------------- Penn Action
# Orden de las 13 articulaciones en labels/NNNN.mat (página oficial del dataset).
PENN_JOINTS: tuple[str | None, ...] = (
    None,  # "head": no tiene equivalente exacto en el esqueleto canónico
    "left_shoulder", "right_shoulder", "left_elbow", "right_elbow",
    "left_wrist", "right_wrist", "left_hip", "right_hip",
    "left_knee", "right_knee", "left_ankle", "right_ankle",
)
# Etiquetas reales de los .mat (comprobadas en las 2326 secuencias el 01/12/2026):
# "squat" (231 secuencias) y "bench_press" (140). La página dice "squats".
PENN_ACTIONS = {"squat": "squat", "bench_press": "bench_press"}  # no incluye peso muerto


@dataclass
class PennSequence:
    seq_id: str
    action: str            # etiqueta original ("squat", "bench_press", ...)
    view: str              # vista aproximada anotada ("front", "side", "back", ...)
    train: bool
    frames_dir: Path
    xy: np.ndarray         # (N, 12, 2) píxeles, orden de JOINTS_EVAL
    visible: np.ndarray    # (N, 12) bool
    bbox: np.ndarray       # (N, 4) x1, y1, x2, y2
    size: tuple[int, int]  # (alto, ancho) según el archivo

    @property
    def scale(self) -> np.ndarray:
        """max(ancho, alto) del cuadro de la persona, por fotograma."""
        return np.maximum(self.bbox[:, 2] - self.bbox[:, 0], self.bbox[:, 3] - self.bbox[:, 1])

    def frame_paths(self) -> list[Path]:
        return sorted(self.frames_dir.glob("*.jpg"))


JOINTS_EVAL: tuple[str, ...] = tuple(j for j in PENN_JOINTS if j)


def _mat_str(v) -> str:
    a = np.asarray(v).ravel()
    return str(a[0]) if a.size else ""


def load_penn_sequence(root: Path, seq_id: str) -> PennSequence:
    from scipy.io import loadmat  # dependencia opcional (requirements-calibration.txt)

    m = loadmat(root / "labels" / f"{seq_id}.mat")
    x, y = np.asarray(m["x"], float), np.asarray(m["y"], float)
    vis = np.asarray(m["visibility"]).astype(bool)
    keep = [i for i, j in enumerate(PENN_JOINTS) if j]
    xy = np.stack([x[:, keep], y[:, keep]], axis=-1)
    dims = np.asarray(m.get("dimensions", [[0, 0, 0]])).ravel()
    n = xy.shape[0]
    bbox = np.asarray(m["bbox"], float)
    if bbox.shape[0] < n:  # en algunas secuencias el último cuadro falta
        bbox = np.vstack([bbox, np.repeat(bbox[-1:], n - bbox.shape[0], axis=0)])
    return PennSequence(
        seq_id=seq_id, action=_mat_str(m["action"]), view=_mat_str(m["pose"]),
        train=int(np.asarray(m["train"]).ravel()[0]) == 1, frames_dir=root / "frames" / seq_id,
        xy=xy, visible=vis[:, keep], bbox=bbox[:n], size=(int(dims[0]), int(dims[1])) if dims.size >= 2 else (0, 0),
    )


def iter_penn(root: Path, actions: set[str] | None = None) -> Iterator[PennSequence]:
    for p in sorted((root / "labels").glob("*.mat")):
        s = load_penn_sequence(root, p.stem)
        if actions is None or s.action in actions:
            yield s


# ------------------------------------------------------------------ RepCount
# Etiquetas reales de la sentadilla en RepCount A (comprobado el 01/12/2026 en
# annotation/*.csv): "squat" (clips stu*) y "squant" (clips train*/val*/test*).
REPCOUNT_SQUAT_LABELS = frozenset({"squat", "squant"})


def is_repcount_squat(action: str) -> bool:
    return action.strip().lower() in REPCOUNT_SQUAT_LABELS


@dataclass
class CountedVideo:
    name: str
    action: str
    count: int
    cycles: list[tuple[int, int]] = field(default_factory=list)  # (inicio, fin) en fotogramas
    split: str = ""
    path: Path | None = None
    subject: str | None = None
    origin: str | None = None  # p. ej. ID del video de YouTube del que sale el clip


def _pairs(bounds: list[int]) -> list[tuple[int, int]]:
    return [(int(bounds[i]), int(bounds[i + 1])) for i in range(0, len(bounds) - 1, 2)]


def load_repcount_csv(path: Path, split: str) -> list[CountedVideo]:
    """Anotación oficial: columnas ``type, name, count, L1, L2, ...`` donde las
    L son fotogramas de inicio y fin de cada ciclo, en pares.

    Una fila sin ``count`` (p. ej. ``push_up stu6_44.mp4`` en train.csv) se
    omite con aviso: un vacío no se convierte en 0. Si es de sentadilla, se
    detiene el proceso, porque faltaría una anotación que sí se usa."""
    out = []
    with path.open(encoding="utf-8-sig", newline="") as f:
        for line, row in enumerate(csv.DictReader(f), start=2):
            if not (row.get("count") or "").strip():
                msg = f"{path.name}, línea {line}: '{row.get('name')}' ({row.get('type')}) sin count"
                if is_repcount_squat(row.get("type") or ""):
                    raise ValueError(f"{msg}: fila de sentadilla incompleta")
                print(f"AVISO: {msg}; se omite")
                continue
            ls = [row[k] for k in row if k and re.fullmatch(r"L\d+", k) and row[k] not in ("", None)]
            bounds = [int(float(v)) for v in ls]
            out.append(CountedVideo(row["name"], row["type"], int(float(row["count"])), _pairs(bounds), split))
    return out


def load_repcount_json(path: Path, split: str) -> list[CountedVideo]:
    """Formato de la réplica en Hugging Face (``cycle_bounds`` en pares)."""
    data = json.loads(path.read_text(encoding="utf-8"))
    items = data if isinstance(data, list) else data.get("annotations", [])
    return [CountedVideo(d["video"], d["action_type"], int(d["count"]), _pairs(d.get("cycle_bounds", [])), split)
            for d in items]


def load_repcount(root: Path) -> list[CountedVideo]:
    """Anotaciones de train/valid/test (CSV oficial o JSON) con su video.

    La división se toma del archivo de anotación y el video se busca primero
    en una carpeta con el nombre de la división (``video/<división>/``): el
    prefijo del nombre del video (train*, val*, test*) NO indica la división.
    """
    by_split: dict[str, dict[str, Path]] = {}
    any_split: dict[str, Path] = {}
    for p in root.rglob("*"):
        if p.suffix.lower() in VIDEO_EXT:
            any_split.setdefault(p.name, p)
            by_split.setdefault(p.parent.name.lower(), {})[p.name] = p
    out: list[CountedVideo] = []
    for split in ("train", "valid", "validation", "test"):
        norm = "valid" if split == "validation" else split
        for ann in sorted(root.rglob(f"{split}.csv")) + sorted(root.rglob(f"{split}*annotations*.json")):
            loader = load_repcount_csv if ann.suffix == ".csv" else load_repcount_json
            for v in loader(ann, norm):
                v.path = by_split.get(split, {}).get(v.name) or by_split.get(norm, {}).get(v.name) \
                    or any_split.get(v.name)
                out.append(v)
    origins = load_repcount_origins(root)
    for v in out:
        v.origin = origins.get(Path(v.name).stem)
    return out


def _xlsx_rows(path: Path) -> list[list[str]]:
    """Primera hoja de un .xlsx como filas de texto, sin dependencias externas."""
    import xml.etree.ElementTree as ET
    import zipfile

    ns = {"m": "http://schemas.openxmlformats.org/spreadsheetml/2006/main"}
    with zipfile.ZipFile(path) as z:
        shared = []
        if "xl/sharedStrings.xml" in z.namelist():
            for si in ET.fromstring(z.read("xl/sharedStrings.xml")).findall("m:si", ns):
                shared.append("".join(t.text or "" for t in si.iter(f"{{{ns['m']}}}t")))
        sheet = sorted(n for n in z.namelist() if n.startswith("xl/worksheets/sheet"))[0]
        rows = []
        for r in ET.fromstring(z.read(sheet)).iter(f"{{{ns['m']}}}row"):
            cells: dict[int, str] = {}
            for c in r.findall("m:c", ns):
                ref = re.match(r"([A-Z]+)", c.get("r", "A")).group(1)
                col = 0
                for ch in ref:
                    col = col * 26 + ord(ch) - 64
                v = c.find("m:v", ns)
                is_ = c.find("m:is", ns)
                if c.get("t") == "s" and v is not None:
                    val = shared[int(v.text)]
                elif is_ is not None:
                    val = "".join(t.text or "" for t in is_.iter(f"{{{ns['m']}}}t"))
                else:
                    val = v.text if v is not None else ""
                cells[col - 1] = val or ""
            rows.append([cells.get(i, "") for i in range(max(cells) + 1)] if cells else [])
    return rows


def load_repcount_origins(root: Path) -> dict[str, str]:
    """{nombre del clip sin extensión: ID de YouTube} desde
    ``original_data/filename_mapping.xlsx`` (columnas ``vid`` y ``rename``).
    Solo cubre los clips ``stu*``; el resto queda sin origen conocido."""
    path = next(iter(root.rglob("filename_mapping.xlsx")), None)
    if path is None:
        return {}
    rows = _xlsx_rows(path)
    if not rows:
        return {}
    head = [h.strip().lower() for h in rows[0]]
    if "vid" not in head or "rename" not in head:
        return {}
    iv, ir = head.index("vid"), head.index("rename")
    return {r[ir].strip(): r[iv].strip() for r in rows[1:] if len(r) > max(iv, ir) and r[ir].strip()}


# ---------------------------------------------------------------- MyDeadlift
MYDEADLIFT_LABELS = {"GB": "correct", "PB": "rounded_back", "LLK": "knees_beyond_toes"}
# División por sujeto publicada por los autores.
MYDEADLIFT_TEST_SUBJECTS = {"04", "07"}


def mydeadlift_label(path: Path) -> str | None:
    for part in reversed(path.parts):
        for code, label in MYDEADLIFT_LABELS.items():
            if re.search(rf"(^|[^A-Za-z]){code}([^A-Za-z]|$)", part):
                return label
    return None


def mydeadlift_subject(path: Path) -> str | None:
    m = re.search(r"(?:subje?c?t?|sub|s)[ _-]?0?(\d{1,2})", path.stem, re.IGNORECASE)
    return f"{int(m.group(1)):02d}" if m else None


def load_mydeadlift(root: Path) -> tuple[list[CountedVideo], list[Path]]:
    """(videos reconocidos, videos sin etiqueta o sujeto identificable).

    Cada video es una repetición completa (descripción del dataset), así que
    el conteo de referencia es 1. Los que no se reconocen se informan, no se
    adivinan."""
    ok, unknown = [], []
    for p in sorted(root.rglob("*")):
        if p.suffix.lower() not in VIDEO_EXT:
            continue
        label, subj = mydeadlift_label(p.relative_to(root)), mydeadlift_subject(p)
        if label is None or subj is None:
            unknown.append(p)
            continue
        split = "test" if subj in MYDEADLIFT_TEST_SUBJECTS else "train"
        ok.append(CountedVideo(p.stem, label, 1, [], split, p, subj))
    return ok, unknown
