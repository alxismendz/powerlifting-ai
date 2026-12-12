"""Progreso de las cargas que registra el deportista (complemento de la tesis).

Este módulo es independiente del motor de evaluación técnica: no usa pose ni
reglas, solo resume lo que el deportista anota (ejercicio, kg, series,
repeticiones, fecha). Solo usa la biblioteca estándar.

Indicadores por día y ejercicio
-------------------------------
* **Carga máxima**: el mayor peso levantado ese día (cualquier número de reps).
* **Volumen**: suma de series × repeticiones × kg.
* **1RM estimado** (fórmula de Epley, 1985: ``kg × (1 + reps / 30)``; con
  1 repetición es el propio peso). Es una estimación, no una medición. Solo se
  calcula con series de hasta ``MAX_REPS_1RM`` repeticiones, porque las
  ecuaciones de predicción pierden precisión cuando hay muchas repeticiones
  (LeSuer et al., 1997).

Además, por ejercicio: mejor carga y mejor 1RM estimado de todo el registro,
con su fecha, y el cambio entre la primera y la última fecha registradas. No
se calcula tendencia estadística ni proyección.
"""
from __future__ import annotations

from collections import defaultdict
from datetime import date
from typing import Any

MAX_REPS_1RM = 10
FORMULA_1RM = "Epley (1985): kg × (1 + repeticiones / 30)"


def rm_estimado(kg: float, reps: int) -> float | None:
    """1RM estimado con Epley; ``None`` si hay demasiadas repeticiones."""
    if reps < 1 or reps > MAX_REPS_1RM:
        return None
    if reps == 1:
        return round(kg, 1)
    return round(kg * (1 + reps / 30), 1)


def _iso(d: date | str) -> str:
    return d if isinstance(d, str) else d.isoformat()


def resumir_cargas(registros: list[dict[str, Any]]) -> dict[str, Any]:
    """``registros``: dicts con exercise, weight_kg, sets, reps, trained_on."""
    por_ej: dict[str, dict[str, list[dict]]] = defaultdict(lambda: defaultdict(list))
    for r in registros:
        por_ej[r["exercise"]][_iso(r["trained_on"])].append(r)

    ejercicios: dict[str, Any] = {}
    for ej, dias in por_ej.items():
        serie = []
        for dia in sorted(dias):
            filas = dias[dia]
            rms = [v for f in filas if (v := rm_estimado(f["weight_kg"], f["reps"])) is not None]
            serie.append({
                "fecha": dia,
                "carga_max": max(f["weight_kg"] for f in filas),
                "volumen": round(sum(f["sets"] * f["reps"] * f["weight_kg"] for f in filas), 1),
                "series": sum(f["sets"] for f in filas),
                "rm_estimado": max(rms) if rms else None,
            })
        mejor_carga = max(serie, key=lambda d: d["carga_max"])
        con_rm = [d for d in serie if d["rm_estimado"] is not None]
        mejor_rm = max(con_rm, key=lambda d: d["rm_estimado"]) if con_rm else None
        primero, ultimo = serie[0], serie[-1]
        ejercicios[ej] = {
            "dias": serie,
            "registros": sum(len(v) for v in dias.values()),
            "mejor_carga": {"kg": mejor_carga["carga_max"], "fecha": mejor_carga["fecha"]},
            "mejor_rm_estimado": (
                {"kg": mejor_rm["rm_estimado"], "fecha": mejor_rm["fecha"]} if mejor_rm else None),
            "cambio_carga_max": (
                round(ultimo["carga_max"] - primero["carga_max"], 1) if len(serie) > 1 else None),
            "desde": primero["fecha"],
            "hasta": ultimo["fecha"],
        }
    return {
        "ejercicios": ejercicios,
        "metodo": {
            "formula_1rm": FORMULA_1RM,
            "max_reps_1rm": MAX_REPS_1RM,
            "nota": "El 1RM es una estimación a partir de series de pocas repeticiones; no reemplaza "
                    "un intento máximo real. Los datos los escribe el propio deportista.",
        },
    }
