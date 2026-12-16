"""Progreso de un deportista a lo largo de sus sesiones (informe experimental).

Solo lee resultados ya guardados (sesiones y repeticiones) y los resume por
ejercicio. No calcula variables biomecánicas nuevas ni define umbrales.

Qué se mide, por sesión
-----------------------
* Repetición **evaluada**: al menos una regla con veredicto (cumple / no cumple).
* Repetición **sin fallas**: evaluada y sin ninguna regla en "no cumple".
* **Tasa de falla** de una regla: no cumple / (cumple + no cumple).
* **Valor medio** de la medida de cada regla, también para las medidas de solo
  referencia (umbral ``null``), que no reciben veredicto.

Umbrales
--------
Los umbrales cambiaron durante el desarrollo (p. ej. sentadilla "sin
descenso" 0,195 → 0,25 el 2026-12-06). Para que una sesión antigua y una
reciente se comparen con el mismo criterio, cada veredicto guardado se
recalcula con el umbral **vigente** en ``config.yaml`` a partir del valor
guardado. Si el umbral vigente es ``null`` la regla queda como solo
referencia. El informe dice cuántos veredictos cambiaron por esto. Todos los
umbrales actuales están en "borrador" (sin validar): el informe lo indica.

Tendencia y proyección (experimental)
-------------------------------------
Recta de mínimos cuadrados ordinarios del indicador de cada sesión frente a
los días transcurridos desde la primera sesión válida:

* Sesión válida: al menos ``MIN_REPS_SESION`` repeticiones evaluadas.
* Tendencia: al menos ``MIN_SESIONES_TENDENCIA`` sesiones válidas que abarquen
  al menos un día. Pendiente por semana con intervalo de confianza del 95 %
  (t de Student, n − 2 grados de libertad). Si el intervalo incluye 0 se
  informa "sin tendencia clara".
* Proyección: además, las sesiones deben abarcar al menos
  ``MIN_DIAS_PROYECCION`` días. El horizonte es el menor entre
  ``HORIZONTE_MAX_DIAS`` y el periodo ya observado (no se extrapola más lejos
  que lo medido). Se da el valor esperado con su intervalo de predicción del
  95 %, recortado a 0–100 % en las tasas. Si el valor esperado mismo sale de
  0–100 %, no se proyecta (la recta ya no describe un porcentaje).

Limitaciones: la recta supone un cambio constante en el tiempo, cada sesión
pesa lo mismo sin importar cuántas repeticiones tenga y las sesiones no son
independientes (mismo deportista, misma cámara). Es una descripción de la
tendencia, no una predicción validada.
"""
from __future__ import annotations

import math
import operator
from collections.abc import Iterable, Mapping
from dataclasses import dataclass
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Any

MIN_REPS_SESION = 3
MIN_SESIONES_TENDENCIA = 5
MIN_DIAS_PROYECCION = 7.0
HORIZONTE_MAX_DIAS = 28.0

_COMPARADORES = {">=": operator.ge, "<=": operator.le, ">": operator.gt, "<": operator.lt}
_CON_VEREDICTO = ("cumple", "no_cumple")

# t de Student bilateral al 95 % (cuantil 0,975) para 1..30 grados de libertad.
_T975 = (12.706, 4.303, 3.182, 2.776, 2.571, 2.447, 2.365, 2.306, 2.262, 2.228,
         2.201, 2.179, 2.160, 2.145, 2.131, 2.120, 2.110, 2.101, 2.093, 2.086,
         2.080, 2.074, 2.069, 2.064, 2.060, 2.056, 2.052, 2.048, 2.045, 2.042)

METODO = {
    "modelo": "Recta de mínimos cuadrados (indicador por sesión frente a días), IC y predicción al 95 % (t de Student)",
    "min_repeticiones_por_sesion": MIN_REPS_SESION,
    "min_sesiones_tendencia": MIN_SESIONES_TENDENCIA,
    "min_dias_proyeccion": MIN_DIAS_PROYECCION,
    "horizonte_max_dias": HORIZONTE_MAX_DIAS,
    "estado": "experimental",
    "nota": ("Los veredictos dependen de umbrales en borrador (sin validar). La tendencia describe los datos "
             "registrados; no es una predicción validada del rendimiento."),
}


def _t975(gl: int) -> float:
    if gl <= 0:
        return float("nan")
    return _T975[gl - 1] if gl <= len(_T975) else 1.96


@dataclass(frozen=True)
class UmbralVigente:
    threshold: float | None
    comparator: str
    threshold_status: str
    description: str
    kind: str


def umbrales_vigentes(carpeta_ejercicios: Path | None = None) -> dict[str, UmbralVigente]:
    """Umbral vigente de cada regla, leído de ``exercises/<id>/config.yaml``."""
    import yaml

    carpeta = carpeta_ejercicios or Path(__file__).resolve().parent / "exercises"
    out: dict[str, UmbralVigente] = {}
    for cfg in sorted(carpeta.glob("*/config*.yaml")):
        datos = yaml.safe_load(cfg.read_text(encoding="utf-8")) or {}
        for r in datos.get("rules") or []:
            umbral = r.get("threshold")
            estado = r.get("threshold_status") or ("pendiente" if umbral is None else "borrador")
            out[r["id"]] = UmbralVigente(None if umbral is None else float(umbral), r.get("comparator", ""),
                                         estado, r.get("description", r["id"]), r.get("kind", ""))
    return out


# --------------------------------------------------------------------- tendencia
def tendencia(xs: list[float], ys: list[float], *, acotar: tuple[float, float] | None = None,
              ultimo_dia: float | None = None) -> dict[str, Any]:
    """Recta de mínimos cuadrados con IC de la pendiente y proyección.

    ``xs`` en días. Devuelve ``disponible: False`` y el motivo si los datos no
    alcanzan los mínimos documentados en el módulo."""
    n = len(xs)
    if n < MIN_SESIONES_TENDENCIA:
        return {"disponible": False, "n": n,
                "motivo": f"Se necesitan al menos {MIN_SESIONES_TENDENCIA} sesiones válidas (hay {n})."}
    if max(xs) - min(xs) < 1.0:
        return {"disponible": False, "n": n, "motivo": "Las sesiones abarcan menos de un día."}
    mx, my = sum(xs) / n, sum(ys) / n
    sxx = sum((x - mx) ** 2 for x in xs)
    sxy = sum((x - mx) * (y - my) for x, y in zip(xs, ys, strict=True))
    b = sxy / sxx
    a = my - b * mx
    residuos = [y - (a + b * x) for x, y in zip(xs, ys, strict=True)]
    sse = sum(r * r for r in residuos)
    gl = n - 2
    s = math.sqrt(sse / gl)
    se_b = s / math.sqrt(sxx)
    t = _t975(gl)
    syy = sum((y - my) ** 2 for y in ys)
    ic = (b - t * se_b, b + t * se_b)
    if ic[1] < 0:
        direccion = "baja"
    elif ic[0] > 0:
        direccion = "sube"
    else:
        direccion = "sin_tendencia_clara"
    out: dict[str, Any] = {
        "disponible": True, "n": n,
        "pendiente_por_semana": b * 7, "ic95_por_semana": [ic[0] * 7, ic[1] * 7],
        "intercepto": a, "r2": (1 - sse / syy) if syy > 0 else None,
        "direccion": direccion, "periodo_dias": max(xs) - min(xs),
    }
    periodo = max(xs) - min(xs)
    if periodo < MIN_DIAS_PROYECCION:
        out["proyeccion"] = {"disponible": False, "motivo": (
            f"Las sesiones abarcan {periodo:.1f} días; la proyección necesita al menos {MIN_DIAS_PROYECCION:.0f}.")}
        return out
    horizonte = min(HORIZONTE_MAX_DIAS, periodo)
    x0 = (ultimo_dia if ultimo_dia is not None else max(xs)) + horizonte
    y0 = a + b * x0
    media = t * s * math.sqrt(1 + 1 / n + (x0 - mx) ** 2 / sxx)
    lo, hi, recortada = y0 - media, y0 + media, False
    if acotar is not None and not acotar[0] <= y0 <= acotar[1]:
        # La recta sale del rango posible (p. ej. más de 100 %): una tendencia
        # lineal no puede proyectarse ahí, así que no se da un valor.
        out["proyeccion"] = {"disponible": False, "motivo": (
            "La recta de tendencia sale del rango posible (0–100 %) dentro del horizonte; "
            "una proyección lineal no aplica.")}
        return out
    if acotar is not None:
        clip = (max(acotar[0], min(acotar[1], v)) for v in (y0, lo, hi))
        y0c, loc, hic = clip
        recortada = (y0c, loc, hic) != (y0, lo, hi)
        y0, lo, hi = y0c, loc, hic
    out["proyeccion"] = {"disponible": True, "horizonte_dias": horizonte, "dia": x0, "valor": y0,
                         "ip95": [lo, hi], "recortada": recortada}
    return out


def _interpretar(t: Mapping[str, Any], mayor_es_mejor: bool | None) -> str:
    if not t.get("disponible"):
        return "datos_insuficientes"
    d = t["direccion"]
    if d == "sin_tendencia_clara" or mayor_es_mejor is None:
        return d
    return "mejora" if (d == "sube") == mayor_es_mejor else "empeora"


# --------------------------------------------------------------------- análisis
def _fecha(v: Any) -> datetime:
    if isinstance(v, datetime):
        dt = v
    else:
        dt = datetime.fromisoformat(str(v).replace("Z", "+00:00"))
    return dt if dt.tzinfo else dt.replace(tzinfo=timezone.utc)


def _reevaluar(regla: Mapping[str, Any], vigentes: Mapping[str, UmbralVigente] | None) -> tuple[str, bool]:
    """Veredicto con el umbral vigente. Devuelve (estado, cambió)."""
    estado = regla.get("status", "")
    if not vigentes or regla.get("rule_id") not in vigentes:
        return estado, False
    u = vigentes[regla["rule_id"]]
    valor = regla.get("value")
    if u.threshold is None:
        nuevo = "no_configurado"
    elif valor is None:
        nuevo = "no_evaluable"
    elif u.comparator in _COMPARADORES:
        nuevo = "cumple" if _COMPARADORES[u.comparator](float(valor), u.threshold) else "no_cumple"
    else:
        return estado, False
    return nuevo, nuevo != estado


def _proporcion(a: int, b: int) -> float | None:
    return a / b if b else None


def analizar_progreso(sesiones: Iterable[Mapping[str, Any]],
                      vigentes: Mapping[str, UmbralVigente] | None = None) -> dict[str, Any]:
    """Resume el progreso por ejercicio.

    ``sesiones``: dicts con ``id``, ``exercise``, ``started_at`` y
    ``repetitions`` (cada una con ``rules``: lista de resultados de regla como
    los guarda el servidor). ``vigentes``: umbrales actuales (ver
    :func:`umbrales_vigentes`); sin ellos se usan los veredictos guardados.
    """
    por_ej: dict[str, list[Mapping[str, Any]]] = {}
    for s in sesiones:
        por_ej.setdefault(s["exercise"], []).append(s)
    ejercicios = {ej: _analizar_ejercicio(lista, vigentes) for ej, lista in sorted(por_ej.items())}
    return {"metodo": METODO, "ejercicios": ejercicios}


def _analizar_ejercicio(sesiones: list[Mapping[str, Any]],
                        vigentes: Mapping[str, UmbralVigente] | None) -> dict[str, Any]:
    sesiones = sorted(sesiones, key=lambda s: _fecha(s["started_at"]))
    reglas: dict[str, dict[str, Any]] = {}
    filas: list[dict[str, Any]] = []
    cambiados = 0
    for s in sesiones:
        por_regla: dict[str, dict[str, Any]] = {}
        reps = evaluadas = sin_fallas = 0
        for rep in s.get("repetitions") or []:
            reps += 1
            con_veredicto = fallo = False
            for r in rep.get("rules") or []:
                rid = r.get("rule_id")
                if not rid:
                    continue
                estado, cambio = _reevaluar(r, vigentes)
                cambiados += cambio
                if rid not in reglas:
                    u = (vigentes or {}).get(rid)
                    reglas[rid] = {
                        "descripcion": u.description if u else r.get("description", rid),
                        "tipo": u.kind if u else r.get("kind", ""),
                        "umbral": u.threshold if u else r.get("threshold"),
                        "comparador": u.comparator if u else r.get("comparator", ""),
                        "estado_umbral": u.threshold_status if u else r.get("threshold_status", ""),
                        "medida": r.get("feature", ""),
                    }
                c = por_regla.setdefault(rid, {"cumple": 0, "no_cumple": 0, "no_evaluable": 0,
                                               "no_configurado": 0, "_valores": []})
                c[estado] = c.get(estado, 0) + 1
                if r.get("value") is not None:
                    c["_valores"].append(float(r["value"]))
                if estado in _CON_VEREDICTO:
                    con_veredicto = True
                    fallo = fallo or estado == "no_cumple"
            if con_veredicto:
                evaluadas += 1
                sin_fallas += not fallo
        for c in por_regla.values():
            vals = c.pop("_valores")
            c["valor_medio"] = sum(vals) / len(vals) if vals else None
            c["tasa_falla"] = _proporcion(c["no_cumple"], c["cumple"] + c["no_cumple"])
        filas.append({
            "id": s["id"], "fecha": _fecha(s["started_at"]).isoformat(),
            "repeticiones": reps, "evaluadas": evaluadas, "sin_fallas": sin_fallas,
            "tasa_sin_fallas": _proporcion(sin_fallas, evaluadas),
            "valida": evaluadas >= MIN_REPS_SESION, "reglas": por_regla,
        })
    for info in reglas.values():
        info["solo_referencia"] = info["umbral"] is None

    validas = [f for f in filas if f["valida"]]
    t0 = _fecha(validas[0]["fecha"]) if validas else None
    for f in filas:
        f["dia"] = (_fecha(f["fecha"]) - t0).total_seconds() / 86400 if t0 else None
    ultimo = max((f["dia"] for f in validas), default=None)

    def serie(clave: str, rid: str | None = None) -> tuple[list[float], list[float]]:
        xs, ys = [], []
        for f in validas:
            v = f[clave] if rid is None else (f["reglas"].get(rid) or {}).get(clave)
            if v is not None:
                xs.append(f["dia"])
                ys.append(v)
        return xs, ys

    def con_fecha(t: dict[str, Any]) -> dict[str, Any]:
        p = t.get("proyeccion") or {}
        if p.get("disponible") and t0 is not None:
            p["fecha"] = (t0 + timedelta(days=p["dia"])).date().isoformat()
        return t

    xs, ys = serie("tasa_sin_fallas")
    t_global = con_fecha(tendencia(xs, ys, acotar=(0.0, 1.0), ultimo_dia=ultimo))
    t_global["interpretacion"] = _interpretar(t_global, mayor_es_mejor=True)
    tendencias_reglas: dict[str, Any] = {}
    for rid, info in reglas.items():
        entrada: dict[str, Any] = {}
        if not info["solo_referencia"]:
            xs, ys = serie("tasa_falla", rid)
            tf = con_fecha(tendencia(xs, ys, acotar=(0.0, 1.0), ultimo_dia=ultimo))
            tf["interpretacion"] = _interpretar(tf, mayor_es_mejor=False)
            entrada["tasa_falla"] = tf
        xs, ys = serie("valor_medio", rid)
        tv = con_fecha(tendencia(xs, ys, ultimo_dia=ultimo))
        tv["interpretacion"] = _interpretar(tv, mayor_es_mejor=None)
        entrada["valor_medio"] = tv
        tendencias_reglas[rid] = entrada

    return {
        "sesiones": filas, "reglas": reglas,
        "totales": {"sesiones": len(filas), "sesiones_validas": len(validas),
                    "repeticiones": sum(f["repeticiones"] for f in filas),
                    "evaluadas": sum(f["evaluadas"] for f in filas),
                    "veredictos_reevaluados": cambiados},
        "mitades": _mitades(validas, reglas),
        "tendencia": {"tasa_sin_fallas": t_global, "reglas": tendencias_reglas},
    }


def _mitades(validas: list[dict[str, Any]], reglas: Mapping[str, Any]) -> dict[str, Any]:
    """Comparación descriptiva: primera mitad de las sesiones válidas frente a
    la segunda (repeticiones agrupadas). Con número impar, la sesión central
    queda fuera."""
    if len(validas) < 2:
        return {"disponible": False, "motivo": "Se necesitan al menos 2 sesiones válidas."}
    k = len(validas) // 2
    partes = (validas[:k], validas[-k:])

    def resumen(grupo: list[dict[str, Any]]) -> dict[str, Any]:
        ev = sum(f["evaluadas"] for f in grupo)
        out = {"sesiones": len(grupo), "evaluadas": ev,
               "tasa_sin_fallas": _proporcion(sum(f["sin_fallas"] for f in grupo), ev), "reglas": {}}
        for rid, info in reglas.items():
            if info["solo_referencia"]:
                continue
            nc = sum((f["reglas"].get(rid) or {}).get("no_cumple", 0) for f in grupo)
            c = sum((f["reglas"].get(rid) or {}).get("cumple", 0) for f in grupo)
            out["reglas"][rid] = {"no_cumple": nc, "con_veredicto": nc + c, "tasa_falla": _proporcion(nc, nc + c)}
        return out

    return {"disponible": True, "primera": resumen(partes[0]), "segunda": resumen(partes[1])}
