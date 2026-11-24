"""El núcleo (``core``) no debe depender de la aplicación, FastAPI ni la BD."""
import ast
from pathlib import Path

CORE = Path(__file__).resolve().parents[1] / "core"
FORBIDDEN = ("app", "fastapi", "starlette", "sqlalchemy", "uvicorn", "pydantic_settings")


def _imports(path: Path) -> set[str]:
    tree = ast.parse(path.read_text(encoding="utf-8"))
    names: set[str] = set()
    for node in ast.walk(tree):
        if isinstance(node, ast.Import):
            names.update(a.name.split(".")[0] for a in node.names)
        elif isinstance(node, ast.ImportFrom) and node.module and node.level == 0:
            names.add(node.module.split(".")[0])
    return names


def test_core_has_no_application_dependencies():
    offenders = {
        str(p.relative_to(CORE)): sorted(_imports(p) & set(FORBIDDEN))
        for p in CORE.rglob("*.py")
        if _imports(p) & set(FORBIDDEN)
    }
    assert offenders == {}


def test_every_exercise_has_its_four_parts():
    for ex in ("squat", "bench_press", "deadlift"):
        for f in ("metrics.py", "features.py", "config.yaml"):
            assert (CORE / "exercises" / ex / f).exists(), (ex, f)
