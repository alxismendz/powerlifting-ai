"""Informe de progreso por deportista (pestaña "Progreso" del panel).

El cálculo está en ``backend/core/progreso.py`` (el mismo que usa el
servidor en ``/api/v1/progress``); aquí solo se lee la base en modo solo
lectura, se dibujan las gráficas y se exportan PNG y CSV para la tesis.
"""
from __future__ import annotations

import csv
import re
import sys
from datetime import datetime, timedelta
from pathlib import Path
from typing import Any

from matplotlib.dates import AutoDateLocator, DateFormatter
from matplotlib.figure import Figure

_BACKEND = Path(__file__).resolve().parents[2] / "backend"
if str(_BACKEND) not in sys.path:
    sys.path.insert(0, str(_BACKEND))

from core.progreso import METODO, analizar_progreso, umbrales_vigentes  # noqa: E402

from .datos import EJERCICIOS, BaseDatos, parse_fecha  # noqa: E402

# Paleta categórica validada (6 tonos, orden fijo) para fondo oscuro y claro.
SERIES = {"oscuro": ("#338ced", "#e76624", "#00a888", "#d28e05", "#e24d8b", "#9887ef"),
          "claro": ("#257de0", "#f47230", "#00b894", "#f2a600", "#ee7fac", "#6a4ce2")}
MARCADORES = ("o", "s", "^", "D", "v", "P")
TEMAS = {
    "oscuro": {"fondo": "#101827", "superficie": "#1D2A3C", "rejilla": "#263449", "texto": "#F8FAFC",
               "secundario": "#AAB8C8"},
    "claro": {"fondo": "#FFFFFF", "superficie": "#FFFFFF", "rejilla": "#E3E6EA", "texto": "#1A1A1A",
              "secundario": "#5A6270"},
}
INTERPRETACION = {"mejora": "mejora", "empeora": "empeora", "sin_tendencia_clara": "sin tendencia clara",
                  "sube": "sube", "baja": "baja", "datos_insuficientes": "datos insuficientes"}


def informe(db: BaseDatos, user_id: str) -> dict[str, Any]:
    return analizar_progreso(db.sesiones_de_usuario(user_id), umbrales_vigentes())


def _pct(v: float | None, dec: int = 0) -> str:
    return "—" if v is None else f"{v * 100:.{dec}f} %"


def _pp(v: float) -> str:
    return f"{v * 100:+.1f} pp"


def texto_resumen(ej: dict[str, Any]) -> str:
    """Resumen en texto plano de un ejercicio (también va al CSV de resumen)."""
    tot = ej["totales"]
    lineas = [f"Sesiones: {tot['sesiones']} ({tot['sesiones_validas']} con al menos "
              f"{METODO['min_repeticiones_por_sesion']} repeticiones evaluadas) · repeticiones: "
              f"{tot['repeticiones']} ({tot['evaluadas']} evaluadas)."]
    if tot["veredictos_reevaluados"]:
        lineas.append(f"{tot['veredictos_reevaluados']} veredictos guardados se recalcularon con el umbral vigente.")
    t = ej["tendencia"]["tasa_sin_fallas"]
    if t["disponible"]:
        lo, hi = t["ic95_por_semana"]
        lineas.append(f"Repeticiones sin fallas: {_pp(t['pendiente_por_semana'])} por semana "
                      f"(IC 95 %: {_pp(lo)} a {_pp(hi)}) → {INTERPRETACION[t['interpretacion']]}.")
        p = t["proyeccion"]
        if p["disponible"]:
            lineas.append(f"Proyección al {p['fecha']} ({p['horizonte_dias']:.0f} días): {_pct(p['valor'])} "
                          f"(intervalo de predicción 95 %: {_pct(p['ip95'][0])} a {_pct(p['ip95'][1])})"
                          + (", recortada a 0–100 %." if p["recortada"] else "."))
        else:
            lineas.append(f"Sin proyección: {p['motivo']}")
    else:
        lineas.append(f"Sin tendencia: {t['motivo']}")
    m = ej["mitades"]
    if m["disponible"]:
        a, b = m["primera"], m["segunda"]
        lineas.append(f"Primeras {a['sesiones']} sesiones vs últimas {b['sesiones']}: sin fallas "
                      f"{_pct(a['tasa_sin_fallas'])} → {_pct(b['tasa_sin_fallas'])}.")
    for rid, info in ej["reglas"].items():
        tr = ej["tendencia"]["reglas"][rid]
        if info["solo_referencia"]:
            tv = tr["valor_medio"]
            extra = (f"{tv['pendiente_por_semana']:+.3g} por semana, {INTERPRETACION[tv['interpretacion']]}"
                     if tv["disponible"] else "sin tendencia (datos insuficientes)")
            lineas.append(f"· {info['descripcion']} (solo referencia, sin veredicto): valor medio {extra}.")
        else:
            tf = tr["tasa_falla"]
            extra = (f"{_pp(tf['pendiente_por_semana'])} por semana, {INTERPRETACION[tf['interpretacion']]}"
                     if tf["disponible"] else "sin tendencia (datos insuficientes)")
            lineas.append(f"· {info['descripcion']}: tasa de falla {extra}.")
    lineas.append("Experimental: umbrales en borrador (sin validar); la tendencia describe lo registrado, "
                  "no es una predicción validada.")
    return "\n".join(lineas)


def dibujar(fig: Figure, ej: dict[str, Any] | None, nombre: str, tema: str = "oscuro") -> None:
    """Dos gráficas, cada una con su propio eje: repeticiones sin fallas
    (con tendencia y proyección) y tasa de falla por regla."""
    c, colores = TEMAS[tema], SERIES[tema]
    fig.clear()
    fig.set_facecolor(c["fondo"])
    ax1, ax2 = fig.subplots(2, 1, sharex=True)
    for ax in (ax1, ax2):
        ax.set_facecolor(c["superficie"])
        for sp in ax.spines.values():
            sp.set_color(c["rejilla"])
        ax.tick_params(colors=c["secundario"], labelsize=8)
        ax.grid(color=c["rejilla"], lw=0.6)
        ax.set_ylim(-3, 103)
    if ej is None or not ej["totales"]["sesiones_validas"]:
        ax1.text(0.5, 0.5, "Sin sesiones con al menos 3 repeticiones evaluadas", ha="center", va="center",
                 color=c["secundario"], transform=ax1.transAxes)
        return
    validas = [f for f in ej["sesiones"] if f["valida"]]
    fechas = [parse_fecha(f["fecha"]) for f in validas]
    ys = [f["tasa_sin_fallas"] * 100 for f in validas]
    ax1.plot(fechas, ys, color=colores[0], marker="o", ms=6, lw=2, label="Por sesión")
    t = ej["tendencia"]["tasa_sin_fallas"]
    titulo = f"{nombre} · repeticiones sin fallas (%)"
    if t["disponible"]:
        t0 = fechas[0]
        dias = [f["dia"] for f in validas]
        b = t["pendiente_por_semana"] / 7
        xs = [min(dias), max(dias)]
        ax1.plot([t0 + timedelta(days=x) for x in xs], [(t["intercepto"] + b * x) * 100 for x in xs],
                 color=c["secundario"], lw=1.5, label="Tendencia")
        p = t["proyeccion"]
        if p["disponible"]:
            xp = t0 + timedelta(days=p["dia"])
            ax1.plot([t0 + timedelta(days=max(dias)), xp], [(t["intercepto"] + b * max(dias)) * 100, p["valor"] * 100],
                     color=c["secundario"], lw=1.5, ls="--")
            lo, hi = p["ip95"]
            ax1.errorbar([xp], [p["valor"] * 100], yerr=[[(p["valor"] - lo) * 100], [(hi - p["valor"]) * 100]],
                         color=c["texto"], marker="D", ms=7, capsize=4, lw=1.2, label="Proyección (IP 95 %)")
        titulo += f" · {INTERPRETACION[t['interpretacion']]}"
    else:
        titulo += " · sin tendencia (datos insuficientes)"
    ax1.set_title(titulo, color=c["texto"], fontsize=10, loc="left")
    ax1.legend(fontsize=8, facecolor=c["superficie"], edgecolor=c["rejilla"], labelcolor=c["texto"], loc="best")

    reglas = [(rid, info) for rid, info in ej["reglas"].items() if not info["solo_referencia"]]
    for i, (rid, info) in enumerate(reglas[:len(colores)]):
        pts = [(parse_fecha(f["fecha"]), f["reglas"][rid]["tasa_falla"] * 100) for f in validas
               if (f["reglas"].get(rid) or {}).get("tasa_falla") is not None]
        if pts:
            ax2.plot([p[0] for p in pts], [p[1] for p in pts], color=colores[i], marker=MARCADORES[i], ms=6, lw=2,
                     label=_corto(info["descripcion"]))
    ax2.set_title("Tasa de falla por regla (%) · umbrales en borrador, sin validar", color=c["texto"],
                  fontsize=10, loc="left")
    if reglas:
        ax2.legend(fontsize=7, facecolor=c["superficie"], edgecolor=c["rejilla"], labelcolor=c["texto"],
                   loc="upper left", bbox_to_anchor=(1.01, 1.0))
    ax2.xaxis.set_major_locator(AutoDateLocator(minticks=3, maxticks=7))
    ax2.xaxis.set_major_formatter(DateFormatter("%d/%m"))
    fig.tight_layout()


def _corto(texto: str, n: int = 38) -> str:
    return texto if len(texto) <= n else texto[: n - 1] + "…"


def _nombre_archivo(texto: str) -> str:
    return re.sub(r"[^A-Za-z0-9_-]+", "_", texto).strip("_")[:40] or "deportista"


def exportar(inf: dict[str, Any], deportista: str, carpeta: Path) -> list[Path]:
    """PNG (fondo blanco, para el documento) y CSV por ejercicio, más un
    resumen en texto. Devuelve los archivos creados."""
    destino = Path(carpeta) / f"{_nombre_archivo(deportista)}_{datetime.now():%Y%m%d_%H%M}"
    destino.mkdir(parents=True, exist_ok=True)
    creados: list[Path] = []
    resumen = [f"Informe de progreso · {deportista} · generado {datetime.now():%d/%m/%Y %H:%M}",
               f"Método: {METODO['modelo']}.", METODO["nota"], ""]
    for ej_id, ej in inf["ejercicios"].items():
        nombre = EJERCICIOS.get(ej_id, ej_id)
        fig = Figure(figsize=(9, 6.5), dpi=150)
        dibujar(fig, ej, nombre, tema="claro")
        png = destino / f"progreso_{ej_id}.png"
        fig.savefig(png, facecolor="white")
        creados.append(png)
        reglas = list(ej["reglas"].items())
        csv_ruta = destino / f"sesiones_{ej_id}.csv"
        with open(csv_ruta, "w", newline="", encoding="utf-8-sig") as fh:
            w = csv.writer(fh, delimiter=";")
            cab = ["fecha_utc", "dia", "valida", "repeticiones", "evaluadas", "sin_fallas", "tasa_sin_fallas"]
            for rid, info in reglas:
                if not info["solo_referencia"]:
                    cab += [f"{rid}_cumple", f"{rid}_no_cumple", f"{rid}_no_evaluable", f"{rid}_tasa_falla"]
                cab.append(f"{rid}_valor_medio")
            w.writerow(cab)
            for f in ej["sesiones"]:
                fila = [f["fecha"], "" if f["dia"] is None else f"{f['dia']:.2f}", int(f["valida"]),
                        f["repeticiones"], f["evaluadas"], f["sin_fallas"], _num(f["tasa_sin_fallas"])]
                for rid, info in reglas:
                    r = f["reglas"].get(rid) or {}
                    if not info["solo_referencia"]:
                        fila += [r.get("cumple", 0), r.get("no_cumple", 0), r.get("no_evaluable", 0),
                                 _num(r.get("tasa_falla"))]
                    fila.append(_num(r.get("valor_medio")))
                w.writerow(fila)
        creados.append(csv_ruta)
        resumen += [nombre, texto_resumen(ej), ""]
    txt = destino / "resumen.txt"
    txt.write_text("\n".join(resumen), encoding="utf-8")
    creados.append(txt)
    return creados


def _num(v: float | None) -> str:
    return "" if v is None else f"{v:.4f}"
