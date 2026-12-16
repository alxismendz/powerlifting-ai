"""Lectura de la base de datos del servidor (siempre en modo solo lectura).

El panel nunca escribe en la base: abre SQLite con ``mode=ro`` para no
interferir con el servidor que la está usando.
"""
from __future__ import annotations

import json
import sqlite3
from dataclasses import dataclass, field
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Any

EJERCICIOS = {"squat": "Sentadilla", "bench_press": "Press de banca", "deadlift": "Peso muerto"}
SENAL = {"squat": "knee_angle", "bench_press": "elbow_angle", "deadlift": "hip_angle"}
# Vistas de cámara (2026-12-16): vista predeterminada y señal del contador de la otra vista.
VISTA_PREDETERMINADA = {"squat": "lateral", "bench_press": "frontal", "deadlift": "lateral"}
NOMBRE_VISTA = {"lateral": "de perfil", "frontal": "de frente"}
SENAL_VISTA = {("squat", "frontal"): "hip_height", ("deadlift", "frontal"): "hip_height",
               ("bench_press", "lateral"): "elbow_angle"}


def senal_de(ejercicio: str, vista: str | None = None) -> str:
    return SENAL_VISTA.get((ejercicio, vista or ""), SENAL.get(ejercicio, "knee_angle"))


def _json(v: Any) -> Any:
    if isinstance(v, str):
        try:
            return json.loads(v)
        except ValueError:
            return None
    return v


def _edad(nacimiento: Any, hoy: datetime | None = None) -> int | None:
    """Edad en años a partir de 'AAAA-MM-DD' (como la guarda el servidor)."""
    try:
        a, m, d = (int(x) for x in str(nacimiento)[:10].split("-"))
    except (TypeError, ValueError):
        return None
    h = hoy or datetime.now()
    return h.year - a - ((h.month, h.day) < (m, d))


def parse_fecha(v: Any) -> datetime | None:
    """Fechas de SQLite (texto, UTC sin zona) a ``datetime`` con zona UTC."""
    if not v:
        return None
    if isinstance(v, datetime):
        dt = v
    else:
        try:
            dt = datetime.fromisoformat(str(v).replace("Z", "+00:00"))
        except ValueError:
            return None
    return dt if dt.tzinfo else dt.replace(tzinfo=timezone.utc)


def hora_local(dt: datetime | None, formato: str = "%d/%m %H:%M") -> str:
    return dt.astimezone().strftime(formato) if dt else "—"


@dataclass
class Sesion:
    id: str
    ejercicio: str
    inicio: datetime | None
    fin: datetime | None
    fotogramas: int
    dispositivo: str
    usuario: str
    repeticiones: int | None
    conteo: str
    fps: float | None
    deteccion: float | None
    jpeg_ms: float | None
    ida_vuelta_ms: float | None
    servidor_ms: float | None
    no_cumple: int
    grabacion: str | None
    resumen: dict = field(default_factory=dict)

    @property
    def activa(self) -> bool:
        return self.fin is None

    @property
    def vista(self) -> str:
        """Vista de la cámara guardada en el resumen (sesiones antiguas: la predeterminada)."""
        return self.resumen.get("view") or VISTA_PREDETERMINADA.get(self.ejercicio, "")

    @property
    def nombre_ejercicio(self) -> str:
        nombre = EJERCICIOS.get(self.ejercicio, self.ejercicio)
        if self.vista and self.vista != VISTA_PREDETERMINADA.get(self.ejercicio):
            nombre += f" ({NOMBRE_VISTA.get(self.vista, self.vista)})"
        return nombre

    @property
    def duracion_s(self) -> float | None:
        if self.inicio is None:
            return None
        fin = self.fin or datetime.now(timezone.utc)
        return (fin - self.inicio).total_seconds()


class BaseDatos:
    """Consultas del panel. Cada llamada abre y cierra su conexión."""

    def __init__(self, ruta: Path) -> None:
        self.ruta = Path(ruta)

    def _con(self) -> sqlite3.Connection:
        if not self.ruta.exists():
            raise FileNotFoundError(f"No existe la base de datos: {self.ruta}")
        con = sqlite3.connect(f"file:{self.ruta.as_posix()}?mode=ro", uri=True, timeout=2)
        con.row_factory = sqlite3.Row
        return con

    def sesiones(self, limite: int = 300, ejercicio: str | None = None) -> list[Sesion]:
        q = ("select s.*, u.display_name as usuario, d.model as modelo from training_sessions s "
             "left join users u on u.id = s.user_id left join devices d on d.id = s.device_id ")
        args: list[Any] = []
        if ejercicio:
            q += "where s.exercise = ? "
            args.append(ejercicio)
        q += "order by s.started_at desc limit ?"
        args.append(limite)
        with self._con() as con:
            return [self._sesion(r) for r in con.execute(q, args)]

    @staticmethod
    def _sesion(r: sqlite3.Row) -> Sesion:
        s = _json(r["summary"]) or {}
        d = s.get("diagnostics") or {}
        reglas = s.get("rules_summary") or {}
        no_cumple = sum(v.get("no_cumple", 0) for v in reglas.values() if isinstance(v, dict))
        if not s and r["ended_at"] is None:
            conteo = "en curso"  # el servidor guarda el resumen al terminar la sesión
        else:
            conteo = s.get("counter_status") or ("activo" if s.get("counter_enabled") else "desactivado")
        dispositivo = r["modelo"] or r["device_id"] or "—"
        return Sesion(
            id=r["id"], ejercicio=r["exercise"], inicio=parse_fecha(r["started_at"]), fin=parse_fecha(r["ended_at"]),
            fotogramas=r["frames"] or 0, dispositivo=dispositivo, usuario=r["usuario"] or "—",
            repeticiones=s.get("repetitions"), conteo=conteo, fps=d.get("received_fps"),
            deteccion=s.get("detection_rate"), jpeg_ms=d.get("phone_jpeg_conversion_ms_mean"),
            ida_vuelta_ms=d.get("phone_round_trip_ms_mean"), servidor_ms=(d.get("timing_ms_mean") or {}).get("total"),
            no_cumple=no_cumple, grabacion=r["recording_path"], resumen=s,
        )

    def repeticiones(self, sesion_id: str) -> list[dict]:
        with self._con() as con:
            rows = con.execute('select "index", start_t, end_t, features, rules from repetitions '
                               'where session_id = ? order by "index"', (sesion_id,)).fetchall()
        return [{"indice": r["index"], "inicio": r["start_t"], "fin": r["end_t"],
                 "caracteristicas": _json(r["features"]) or {}, "reglas": _json(r["rules"]) or []} for r in rows]

    def deportistas(self) -> list[dict]:
        """Deportistas con cuenta (``accounts`` + ``competition_profiles`` +
        último peso de ``bodyweights``, desde 2026-12-06) y el usuario local de
        las sesiones sin cuenta. Bases antiguas sin esas tablas: solo usuarios.
        Nunca lee hashes de contraseñas ni tokens."""
        with self._con() as con:
            tablas = {r[0] for r in con.execute("select name from sqlite_master where type='table'")}
            hay_cuentas = {"accounts", "competition_profiles", "bodyweights"} <= tablas
            if hay_cuentas:
                perfil = ("a.email, a.phone, a.email_verified_at, a.role, p.sex, p.birth_date, p.height_cm, "
                          "p.modality, (select b.weight_kg from bodyweights b where b.user_id = u.id "
                          "order by b.measured_at desc limit 1) as peso")
                union = ("left join accounts a on a.user_id = u.id "
                         "left join competition_profiles p on p.user_id = u.id ")
            else:
                perfil = ("null as email, null as phone, null as email_verified_at, null as role, null as sex, "
                          "null as birth_date, null as height_cm, null as modality, null as peso")
                union = ""
            q = (f"select u.id, u.display_name, u.created_at, {perfil}, count(s.id) as sesiones, "
                 "max(s.started_at) as ultima from users u " + union +
                 "left join training_sessions s on s.user_id = u.id group by u.id order by ultima desc")
            out = []
            for r in con.execute(q):
                por = {e: n for e, n in con.execute(
                    "select exercise, count(*) from training_sessions where user_id = ? group by exercise", (r["id"],))}
                reps = 0
                for (summ,) in con.execute("select summary from training_sessions where user_id = ?", (r["id"],)):
                    reps += (_json(summ) or {}).get("repetitions") or 0
                out.append({"id": r["id"], "nombre": r["display_name"], "correo": r["email"], "telefono": r["phone"],
                            "cuenta": r["email"] is not None, "verificado": r["email_verified_at"] is not None,
                            "rol": r["role"],
                            "sexo": {"M": "Masculino", "F": "Femenino"}.get(r["sex"], "—"),
                            "edad": _edad(r["birth_date"]), "estatura": r["height_cm"], "peso": r["peso"],
                            "modalidad": {"raw": "Raw", "equipado": "Equipado"}.get(r["modality"], "—"),
                            "alta": parse_fecha(r["created_at"]), "sesiones": r["sesiones"],
                            "ultima": parse_fecha(r["ultima"]), "por_ejercicio": por, "repeticiones": reps})
            return out

    def sesiones_de_usuario(self, user_id: str) -> list[dict]:
        """Sesiones de un usuario con las reglas de cada repetición, en el
        formato que espera ``core.progreso.analizar_progreso``."""
        with self._con() as con:
            ses = con.execute("select id, exercise, started_at from training_sessions where user_id = ? "
                              "order by started_at", (user_id,)).fetchall()
            out = []
            for s in ses:
                reps = con.execute('select rules from repetitions where session_id = ? order by "index"',
                                   (s["id"],)).fetchall()
                fecha = parse_fecha(s["started_at"])
                if fecha is None:
                    continue
                out.append({"id": s["id"], "exercise": s["exercise"], "started_at": fecha,
                            "repetitions": [{"rules": _json(r["rules"]) or []} for r in reps]})
        return out

    def dispositivos(self) -> list[dict]:
        q = ("select d.*, count(s.id) as sesiones from devices d left join training_sessions s on s.device_id = d.id "
             "group by d.id order by d.last_seen desc")
        with self._con() as con:
            return [{"id": r["id"], "modelo": r["model"] or "—", "plataforma": r["platform"],
                     "version_app": r["app_version"] or "—", "visto": parse_fecha(r["last_seen"]),
                     "sesiones": r["sesiones"]} for r in con.execute(q)]

    def resumen(self) -> dict:
        hoy = datetime.now().astimezone().replace(hour=0, minute=0, second=0, microsecond=0)
        sesiones = self.sesiones(limite=100000)
        de_hoy = [s for s in sesiones if s.inicio and s.inicio >= hoy]
        return {
            "total": len(sesiones),
            "activas": [s for s in sesiones if s.activa and s.inicio
                        and datetime.now(timezone.utc) - s.inicio < timedelta(hours=6)],
            "hoy": len(de_hoy),
            "repeticiones_hoy": sum(s.repeticiones or 0 for s in de_hoy),
            "por_ejercicio": {e: sum(1 for s in sesiones if s.ejercicio == e) for e in EJERCICIOS},
        }


def senal_grabada(datasets: Path, ruta_relativa: str | None, ejercicio: str,
                  vista: str | None = None) -> list[tuple[float, float]]:
    """(t en s desde el inicio, valor) de la señal del contador guardada en ``landmarks.jsonl``."""
    if not ruta_relativa:
        return []
    f = Path(datasets) / ruta_relativa
    if not f.exists():
        return []
    clave = senal_de(ejercicio, vista)
    out, t0 = [], None
    for linea in f.read_text(encoding="utf-8").splitlines():
        if not linea.strip():
            continue
        d = json.loads(linea)
        t0 = d["t"] if t0 is None else t0
        v = (d.get("metrics") or {}).get(clave)
        if v is not None:
            out.append((d["t"] - t0, float(v)))
    return out


def inicio_grabacion(datasets: Path, ruta_relativa: str | None) -> float | None:
    """Instante ``t`` (reloj del teléfono, s) del primer fotograma grabado."""
    if not ruta_relativa or not (Path(datasets) / ruta_relativa).exists():
        return None
    with open(Path(datasets) / ruta_relativa, encoding="utf-8") as fh:
        for linea in fh:
            if linea.strip():
                return float(json.loads(linea)["t"])
    return None
