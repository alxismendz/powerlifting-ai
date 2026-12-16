"""Variables 2D para la vista frontal (cámara delante del deportista).

De frente no se ve la flexión de rodilla ni de cadera (el muslo apunta hacia
la cámara y se acorta en la imagen), pero sí lo que pasa en el plano frontal:
rodillas hacia dentro o hacia fuera, inclinación lateral de hombros, cadera y
barra, desplazamiento lateral de la cadera y la altura de la cadera.

Todas las funciones devuelven ``None`` si falta algún punto. Ninguna define
un criterio técnico: solo miden. Los umbrales viven en ``config_frontal.yaml``.
"""
from __future__ import annotations

import math

from core.biomechanics.kinematics import Points, joint_angle


def midpoint_x(points: Points, a: str, b: str) -> float | None:
    if a not in points or b not in points:
        return None
    return (points[a].x + points[b].x) / 2


def tilt_from_horizontal(points: Points, a: str, b: str) -> float | None:
    """Inclinación de la recta a-b respecto a la horizontal (0° = nivelada).

    Valor absoluto en grados (0-90). Válido solo con la cámara nivelada."""
    if a not in points or b not in points:
        return None
    dx = abs(points[b].x - points[a].x)
    dy = abs(points[b].y - points[a].y)
    if dx == 0 and dy == 0:
        return None
    return math.degrees(math.atan2(dy, dx))


def knee_valgus(points: Points, side: str, midline_x: float | None) -> float | None:
    """Ángulo de proyección en el plano frontal de la rodilla (FPPA), con signo.

    ``180 - ángulo cadera-rodilla-tobillo`` en la imagen: 0° = cadera, rodilla
    y tobillo alineados. Positivo = la rodilla queda hacia dentro (hacia la
    línea media del cuerpo) de la recta cadera-tobillo (valgo); negativo =
    hacia fuera (varo). ``midline_x``: x de la línea media (centro de las
    caderas), que define qué es "hacia dentro" sin depender del espejo de la
    cámara.
    """
    h, k, a = f"{side}_hip", f"{side}_knee", f"{side}_ankle"
    angle = joint_angle(points, h, k, a)
    if angle is None or midline_x is None:
        return None
    ph, pk, pa = points[h], points[k], points[a]
    if pa.y == ph.y:
        return None
    # x de la recta cadera-tobillo a la altura de la rodilla.
    f = (pk.y - ph.y) / (pa.y - ph.y)
    line_x = ph.x + f * (pa.x - ph.x)
    inward = midline_x - line_x
    dx = pk.x - line_x
    if inward == 0 or dx == 0:
        return 0.0
    return (180.0 - angle) * (1.0 if (dx > 0) == (inward > 0) else -1.0)


def knee_width_ratio(points: Points) -> float | None:
    """Separación entre rodillas dividida por la separación entre tobillos.

    1 = rodillas tan separadas como los tobillos; < 1 = rodillas más juntas
    (hacia dentro); > 1 = más abiertas."""
    need = ("left_knee", "right_knee", "left_ankle", "right_ankle")
    if any(n not in points for n in need):
        return None
    ankles = abs(points["left_ankle"].x - points["right_ankle"].x)
    if ankles == 0:
        return None
    return abs(points["left_knee"].x - points["right_knee"].x) / ankles


def mean_vertical_gap(points: Points, upper: str, lower: str) -> float | None:
    """Media de ambos lados de ``y_lower - y_upper`` (positivo = ``upper`` más
    arriba). Usa un solo lado si el otro no se ve."""
    vals = [points[f"{s}_{lower}"].y - points[f"{s}_{upper}"].y
            for s in ("left", "right") if f"{s}_{lower}" in points and f"{s}_{upper}" in points]
    return sum(vals) / len(vals) if vals else None


def mean_y(points: Points, joint: str) -> float | None:
    vals = [points[f"{s}_{joint}"].y for s in ("left", "right") if f"{s}_{joint}" in points]
    return sum(vals) / len(vals) if vals else None


def mean_length(points: Points, a: str, b: str) -> float | None:
    """Longitud media del segmento a-b de ambos lados (un lado si falta el otro)."""
    vals = [math.hypot(points[f"{s}_{a}"].x - points[f"{s}_{b}"].x, points[f"{s}_{a}"].y - points[f"{s}_{b}"].y)
            for s in ("left", "right") if f"{s}_{a}" in points and f"{s}_{b}" in points]
    vals = [v for v in vals if v > 0]
    return sum(vals) / len(vals) if vals else None


def worst(*values: float | None) -> float | None:
    """El mayor de los valores disponibles (p. ej. la rodilla más hacia dentro)."""
    vals = [v for v in values if v is not None]
    return max(vals) if vals else None
