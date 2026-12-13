"""Corrección de datos de deportistas desde el panel (solo el administrador,
en la laptop del servidor).

Es la única parte del panel que escribe en la base. Para que un error se
pueda deshacer:

* valida con las mismas reglas que el registro de la app
  (``backend/app/api/auth.py``);
* antes de cada cambio guarda una copia completa de la base en
  ``<carpeta de la base>/copias_panel/`` (API de copia de SQLite, segura con
  el servidor encendido);
* anota en ``ediciones_panel.log`` (carpeta de logs) quién, qué campo, el
  valor anterior y el nuevo.

No toca contraseñas, tokens, sesiones ni repeticiones.
"""
from __future__ import annotations

import re
import sqlite3
from dataclasses import dataclass
from datetime import date, datetime
from pathlib import Path
from typing import Any

_EMAIL_RE = re.compile(r"^[^@\s]+@[^@\s]+\.[A-Za-z]{2,}$")
_PHONE_RE = re.compile(r"^\+?[0-9]{9,15}$")

#: Campos editables con su nombre visible, en el orden del formulario.
CAMPOS = {
    "nombre": "Nombre",
    "apellido": "Apellido",
    "correo": "Correo",
    "telefono": "Teléfono",
    "sexo": "Sexo (F/M)",
    "nacimiento": "Fecha de nacimiento (AAAA-MM-DD)",
    "estatura": "Estatura (cm)",
    "peso": "Peso corporal (kg)",
    "modalidad": "Modalidad (raw/equipado)",
    "club": "Club",
}


class ErrorEdicion(ValueError):
    """Dato no válido: el mensaje se muestra tal cual al administrador."""


def _edad(n: date, hoy: date | None = None) -> int:
    h = hoy or date.today()
    return h.year - n.year - ((h.month, h.day) < (n.month, n.day))


def _numero(v: str, campo: str, lo: float, hi: float) -> float:
    try:
        x = float(str(v).replace(",", ".").strip())
    except ValueError:
        raise ErrorEdicion(f"{CAMPOS[campo]}: escribe un número") from None
    if not lo <= x <= hi:
        raise ErrorEdicion(f"{CAMPOS[campo]}: debe estar entre {lo:g} y {hi:g}")
    return x


def normalizar(campo: str, valor: Any) -> Any:
    """Valida y normaliza un valor escrito en el formulario."""
    v = "" if valor is None else str(valor).strip()
    if campo in ("nombre", "apellido"):
        if not v:
            raise ErrorEdicion(f"{CAMPOS[campo]}: no puede quedar vacío")
        if len(v) > 80:
            raise ErrorEdicion(f"{CAMPOS[campo]}: máximo 80 caracteres")
        return v
    if campo == "correo":
        v = v.lower()
        if not _EMAIL_RE.match(v) or len(v) > 255:
            raise ErrorEdicion("Correo no válido")
        return v
    if campo == "telefono":
        if not v or v == "—":
            return None
        v = re.sub(r"[\s-]", "", v)
        if not _PHONE_RE.match(v):
            raise ErrorEdicion("Teléfono no válido (9 a 15 dígitos, puede empezar con +)")
        return v
    if campo == "sexo":
        v = v.upper()[:1]
        if v not in ("F", "M"):
            raise ErrorEdicion("Sexo: escribe F o M")
        return v
    if campo == "nacimiento":
        try:
            n = date.fromisoformat(v)
        except ValueError:
            raise ErrorEdicion("Fecha de nacimiento: usa el formato AAAA-MM-DD") from None
        if not 10 <= _edad(n) <= 100:
            raise ErrorEdicion("Fecha de nacimiento fuera de rango (10 a 100 años)")
        return n.isoformat()
    if campo == "estatura":
        return _numero(v, campo, 100, 230)
    if campo == "peso":
        return _numero(v, campo, 30, 250)
    if campo == "modalidad":
        v = v.lower()
        if v not in ("raw", "equipado"):
            raise ErrorEdicion("Modalidad: escribe raw o equipado")
        return v
    if campo == "club":
        if len(v) > 120:
            raise ErrorEdicion("Club: máximo 120 caracteres")
        return v or None
    raise ErrorEdicion(f"Campo desconocido: {campo}")


@dataclass
class Resultado:
    cambios: dict[str, tuple[Any, Any]]
    copia: Path | None


class EditorDeportistas:
    def __init__(self, ruta_db: Path, carpeta_logs: Path) -> None:
        self.ruta = Path(ruta_db)
        self.copias = self.ruta.parent / "copias_panel"
        self.registro = Path(carpeta_logs) / "ediciones_panel.log"

    def _con(self) -> sqlite3.Connection:
        if not self.ruta.exists():
            raise FileNotFoundError(f"No existe la base de datos: {self.ruta}")
        con = sqlite3.connect(self.ruta, timeout=10)
        con.row_factory = sqlite3.Row
        return con

    def leer(self, user_id: str) -> dict[str, Any]:
        """Valores actuales. ``cuenta`` es False para el usuario local (solo nombre)."""
        with self._con() as con:
            u = con.execute("select id, display_name from users where id = ?", (user_id,)).fetchone()
            if u is None:
                raise ErrorEdicion("No existe ese deportista")
            a = con.execute("select first_name, last_name, email, phone from accounts where user_id = ?",
                            (user_id,)).fetchone()
            if a is None:
                return {"cuenta": False, "nombre": u["display_name"]}
            p = con.execute("select sex, birth_date, height_cm, modality, club from competition_profiles "
                            "where user_id = ?", (user_id,)).fetchone()
            b = con.execute("select weight_kg from bodyweights where user_id = ? order by measured_at desc, id desc "
                            "limit 1", (user_id,)).fetchone()
        return {
            "cuenta": True, "nombre": a["first_name"], "apellido": a["last_name"], "correo": a["email"],
            "telefono": a["phone"], "sexo": p["sex"] if p else None,
            "nacimiento": str(p["birth_date"])[:10] if p and p["birth_date"] else None,
            "estatura": p["height_cm"] if p else None, "modalidad": p["modality"] if p else None,
            "club": p["club"] if p else None, "peso": b["weight_kg"] if b else None,
        }

    def guardar(self, user_id: str, valores: dict[str, Any], autor: str = "administrador") -> Resultado:
        """Valida ``valores`` (texto del formulario), guarda una copia de la
        base y aplica solo los campos que cambiaron, en una transacción."""
        actual = self.leer(user_id)
        permitidos = CAMPOS if actual["cuenta"] else {"nombre": CAMPOS["nombre"]}
        nuevos: dict[str, Any] = {}
        for campo, valor in valores.items():
            if campo not in permitidos:
                continue
            if not actual["cuenta"] and campo == "nombre":
                v = str(valor).strip()
                if not v or len(v) > 120:
                    raise ErrorEdicion("Nombre: entre 1 y 120 caracteres")
            else:
                v = normalizar(campo, valor)
            if v != actual.get(campo):
                nuevos[campo] = v
        if not nuevos:
            return Resultado({}, None)
        perfil = {"sexo", "nacimiento", "estatura", "modalidad", "club"}
        if actual["cuenta"] and perfil & nuevos.keys() and actual["sexo"] is None:
            faltan = [CAMPOS[c] for c in ("sexo", "nacimiento", "estatura") if c not in nuevos]
            if faltan:
                raise ErrorEdicion("Este deportista no tiene perfil: completa también " + ", ".join(faltan))

        copia = self._copiar()
        ahora = datetime.now().isoformat(sep=" ", timespec="seconds")
        con = self._con()
        try:
            with con:
                if "correo" in nuevos:
                    otro = con.execute("select user_id from accounts where lower(email) = ? and user_id <> ?",
                                       (nuevos["correo"], user_id)).fetchone()
                    if otro:
                        raise ErrorEdicion("Ese correo ya lo usa otra cuenta")
                if not actual["cuenta"]:
                    con.execute("update users set display_name = ? where id = ?", (nuevos["nombre"], user_id))
                else:
                    cols = {"nombre": "first_name", "apellido": "last_name", "correo": "email", "telefono": "phone"}
                    sets = {cols[c]: v for c, v in nuevos.items() if c in cols}
                    if sets:
                        con.execute(f"update accounts set {', '.join(f'{k} = ?' for k in sets)} where user_id = ?",
                                    (*sets.values(), user_id))
                    if "nombre" in nuevos or "apellido" in nuevos:
                        n = nuevos.get("nombre", actual["nombre"])
                        ap = nuevos.get("apellido", actual["apellido"])
                        con.execute("update users set display_name = ? where id = ?", (f"{n} {ap}", user_id))
                    pcols = {"sexo": "sex", "nacimiento": "birth_date", "estatura": "height_cm",
                             "modalidad": "modality", "club": "club"}
                    psets = {pcols[c]: v for c, v in nuevos.items() if c in pcols}
                    if psets:
                        if actual["sexo"] is None:
                            psets.setdefault("modality", "raw")
                            con.execute(f"insert into competition_profiles (user_id, {', '.join(psets)}, updated_at) "
                                        f"values (?, {', '.join('?' for _ in psets)}, ?)",
                                        (user_id, *psets.values(), ahora))
                        else:
                            con.execute(f"update competition_profiles set {', '.join(f'{k} = ?' for k in psets)}, "
                                        "updated_at = ? where user_id = ?", (*psets.values(), ahora, user_id))
                    if "peso" in nuevos:
                        # Corrige el último peso anotado (es un error de escritura, no un pesaje nuevo).
                        ult = con.execute("select id from bodyweights where user_id = ? "
                                          "order by measured_at desc, id desc limit 1", (user_id,)).fetchone()
                        if ult:
                            con.execute("update bodyweights set weight_kg = ? where id = ?", (nuevos["peso"], ult["id"]))
                        else:
                            con.execute("insert into bodyweights (user_id, weight_kg, measured_at) values (?, ?, ?)",
                                        (user_id, nuevos["peso"], ahora))
        except sqlite3.IntegrityError as e:
            raise ErrorEdicion(f"La base rechazó el cambio: {e}") from None
        finally:
            con.close()

        cambios = {c: (actual.get(c), v) for c, v in nuevos.items()}
        self.registro.parent.mkdir(parents=True, exist_ok=True)
        with open(self.registro, "a", encoding="utf-8") as f:
            for c, (antes, despues) in cambios.items():
                f.write(f"{ahora}\t{autor}\t{user_id}\t{c}\t{antes!r} -> {despues!r}\tcopia={copia.name}\n")
        return Resultado(cambios, copia)

    def _copiar(self) -> Path:
        self.copias.mkdir(parents=True, exist_ok=True)
        destino = self.copias / f"{self.ruta.stem}_{datetime.now():%Y%m%d_%H%M%S_%f}.db"
        origen = sqlite3.connect(self.ruta, timeout=10)
        try:
            copia = sqlite3.connect(destino)
            with copia:
                origen.backup(copia)
            copia.close()
        finally:
            origen.close()
        return destino
