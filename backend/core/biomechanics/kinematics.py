"""Variables cinemáticas 2D (plano de la imagen, eje y hacia abajo).

Las ecuaciones corresponden al Capítulo II, apartado 2.3.1 de la tesis
(ángulo articular con atan2, inclinación del tronco, profundidad
normalizada, índice de simetría y velocidad por diferencias).
Todas las funciones devuelven ``None`` si falta algún punto: el sistema
prefiere declarar "no evaluable" antes que calcular con datos incompletos.
"""
from __future__ import annotations

import math
from collections.abc import Mapping
from typing import Protocol


class PointLike(Protocol):
    x: float
    y: float
    confidence: float


Points = Mapping[str, PointLike]


def joint_angle(points: Points, a: str, b: str, c: str) -> float | None:
    """Ángulo en el vértice ``b`` entre los segmentos b->a y b->c (0-180°)."""
    if a not in points or b not in points or c not in points:
        return None
    pa, pb, pc = points[a], points[b], points[c]
    ax, ay = pa.x - pb.x, pa.y - pb.y
    cx, cy = pc.x - pb.x, pc.y - pb.y
    if (ax == 0 and ay == 0) or (cx == 0 and cy == 0):
        return None
    cross = abs(ax * cy - ay * cx)
    dot = ax * cx + ay * cy
    return math.degrees(math.atan2(cross, dot))


def inclination_from_vertical(points: Points, lower: str, upper: str) -> float | None:
    """Inclinación del segmento lower->upper respecto a la vertical (0° = vertical).

    Válido solo si la cámara está nivelada.
    """
    if lower not in points or upper not in points:
        return None
    dx = points[upper].x - points[lower].x
    dy = points[upper].y - points[lower].y
    if dx == 0 and dy == 0:
        return None
    return math.degrees(math.atan2(abs(dx), -dy))


def segment_length(points: Points, a: str, b: str) -> float | None:
    if a not in points or b not in points:
        return None
    return math.hypot(points[a].x - points[b].x, points[a].y - points[b].y)


def normalized_vertical_offset(points: Points, a: str, b: str, ref_a: str, ref_b: str) -> float | None:
    """(y_a - y_b) / longitud(ref_a, ref_b). Positivo = ``a`` está más abajo que ``b``.

    Ejemplo: profundidad de sentadilla = offset(cadera, rodilla) normalizado
    por la longitud del muslo.
    """
    if a not in points or b not in points:
        return None
    length = segment_length(points, ref_a, ref_b)
    if not length:
        return None
    return (points[a].y - points[b].y) / length


def normalized_horizontal_offset(points: Points, a: str, b: str, ref_a: str, ref_b: str) -> float | None:
    """(x_a - x_b) / longitud de referencia. El signo depende del lado de la vista."""
    if a not in points or b not in points:
        return None
    length = segment_length(points, ref_a, ref_b)
    if not length:
        return None
    return (points[a].x - points[b].x) / length


def symmetry_index(left: float | None, right: float | None) -> float | None:
    """Índice de simetría en % (0 = simétrico)."""
    if left is None or right is None:
        return None
    mean = (left + right) / 2
    if mean == 0:
        return None
    return abs(left - right) / mean * 100.0


def best_side(points: Points, joints: tuple[str, ...]) -> str | None:
    """Lado ("left"/"right") con mayor confianza media en los ``joints`` dados.

    En vista lateral, la extremidad lejana está ocluida por el propio cuerpo.
    """
    scores: dict[str, float] = {}
    for side in ("left", "right"):
        vals = [points[f"{side}_{j}"].confidence for j in joints if f"{side}_{j}" in points]
        if len(vals) == len(joints):
            scores[side] = sum(vals) / len(vals)
    if not scores:
        return None
    return max(scores, key=scores.get)  # type: ignore[arg-type]


class Differentiator:
    """Derivada temporal por diferencias hacia atrás sobre una señal ya filtrada."""

    def __init__(self) -> None:
        self._prev: tuple[float, float] | None = None

    def reset(self) -> None:
        self._prev = None

    def __call__(self, value: float | None, t: float) -> float | None:
        if value is None:
            self._prev = None
            return None
        prev = self._prev
        self._prev = (value, t)
        if prev is None or t <= prev[1]:
            return None
        return (value - prev[0]) / (t - prev[1])
