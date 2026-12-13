"""Peso de la barra en cada sesión y su progreso (complemento de la tesis).

El deportista anota en el historial con cuánto peso hizo la serie de cada
sesión. Las repeticiones salen del conteo de la sesión (o de su corrección).
Este módulo no usa pose ni reglas: solo resume esas anotaciones, por eso el
informe lo muestra en una gráfica aparte de la técnica. Solo usa la
biblioteca estándar.

Indicadores por día y ejercicio
-------------------------------
* **Carga máxima**: el mayor peso usado ese día.
* **Volumen**: suma de repeticiones × kg de las sesiones del día.
* **1RM estimado** (fórmula de Epley, 1985: ``kg × (1 + reps / 30)``; con
  1 repetición es el propio peso). Es una estimación, no una medición. Solo se
  calcula con series de 1 a ``MAX_REPS_1RM`` repeticiones, porque las
  ecuaciones de predicción pierden precisión con muchas repeticiones
  (LeSuer et al., 1997).

Además, por ejercicio: mejor carga y mejor 1RM estimado con su fecha, y el
cambio de la carga máxima entre el primer y el último día con peso. No se
calcula tendencia estadística ni proyección.
"""
from __future__ import annotations

from collections import defaultdict
from datetime import date, datetime
from typing import Any

MAX_REPS_1RM = 10
FORMULA_1RM = "Epley (1985): kg × (1 + repeticiones / 30)"


def rm_estimado(kg: float, reps: int | None) -> float | None:
    """1RM estimado con Epley; ``None`` sin repeticiones o con demasiadas."""
    if reps is None or reps < 1 or reps > MAX_REPS_1RM:
        return None
    if reps == 1:
        return round(kg, 1)
    return round(kg * (1 + reps / 30), 1)


def _dia(f: date | datetime | str) -> str:
    if isinstance(f, str):
        return f[:10]
    return (f.date() if isinstance(f, datetime) else f).isoformat()


def resumir_cargas(sesiones: list[dict[str, Any]]) -> dict[str, Any]:
    """``sesiones``: dicts con session_id, exercise, weight_kg, reps y started_at."""
    por_ej: dict[str, dict[str, list[dict]]] = defaultdict(lambda: defaultdict(list))
    for s in sesiones:
        por_ej[s["exercise"]][_dia(s["started_at"])].append(s)

    ejercicios: dict[str, Any] = {}
    for ej, dias in por_ej.items():
        serie = []
        for dia in sorted(dias):
            filas = dias[dia]
            rms = [v for f in filas if (v := rm_estimado(f["weight_kg"], f["reps"])) is not None]
            serie.append({
                "fecha": dia,
                "carga_max": max(f["weight_kg"] for f in filas),
                "volumen": round(sum((f["reps"] or 0) * f["weight_kg"] for f in filas), 1),
                "sesiones": len(filas),
                "rm_estimado": max(rms) if rms else None,
            })
        mejor_carga = max(serie, key=lambda d: d["carga_max"])
        con_rm = [d for d in serie if d["rm_estimado"] is not None]
        mejor_rm = max(con_rm, key=lambda d: d["rm_estimado"]) if con_rm else None
        primero, ultimo = serie[0], serie[-1]
        ejercicios[ej] = {
            "dias": serie,
            "sesiones_con_peso": sum(len(v) for v in dias.values()),
            "mejor_carga": {"kg": mejor_carga["carga_max"], "fecha": mejor_carga["fecha"]},
            "mejor_rm_estimado": (
                {"kg": mejor_rm["rm_estimado"], "fecha": mejor_rm["fecha"]} if mejor_rm else None),
            "cambio_carga_max": (
                round(ultimo["carga_max"] - primero["carga_max"], 1) if len(serie) > 1 else None),
        }
    return {
        "ejercicios": ejercicios,
        "metodo": {
            "formula_1rm": FORMULA_1RM,
            "max_reps_1rm": MAX_REPS_1RM,
            "nota": "El peso lo anota el deportista en cada sesión. El 1RM es una estimación a partir "
                    "de series de pocas repeticiones; no reemplaza un intento máximo real.",
        },
    }
