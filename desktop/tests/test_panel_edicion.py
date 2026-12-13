"""Pruebas de la corrección de datos de deportistas desde el panel."""
import sqlite3
import sys
from datetime import date, datetime, timezone
from pathlib import Path

import pytest

RAIZ = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(RAIZ / "backend"))
sys.path.insert(0, str(RAIZ))

from desktop.panel.edicion import EditorDeportistas, ErrorEdicion, normalizar  # noqa: E402


@pytest.fixture
def editor(tmp_path):
    from app.database.models import Base  # esquema real del servidor
    from sqlalchemy import create_engine

    ruta = tmp_path / "data" / "prueba.db"
    ruta.parent.mkdir()
    Base.metadata.create_all(create_engine(f"sqlite:///{ruta.as_posix()}"))
    ahora = str(datetime.now(timezone.utc).replace(tzinfo=None))
    con = sqlite3.connect(ruta)
    for uid, nombre in (("u1", "KathyLIKA1 C"), ("u2", "Otro Atleta"), ("u0", "Usuario local")):
        con.execute("insert into users (id, display_name, created_at) values (?, ?, ?)", (uid, nombre, ahora))
    for uid, n, a, correo in (("u1", "KathyLIKA1", "C", "kathy@example.com"), ("u2", "Otro", "Atleta", "otro@example.com")):
        con.execute("insert into accounts (user_id, first_name, last_name, email, phone, password_hash, role, "
                    "email_verified_at, consent_version, consent_at, research_consent, failed_logins, created_at) "
                    "values (?, ?, ?, ?, null, 'HASH', 'athlete', ?, 'v1', ?, 0, 0, ?)",
                    (uid, n, a, correo, ahora, ahora, ahora))
    con.execute("insert into competition_profiles (user_id, birth_date, sex, height_cm, modality, updated_at) "
                "values ('u1', '2004-05-01', 'F', 166, 'raw', ?)", (ahora,))
    con.execute("insert into bodyweights (user_id, weight_kg, measured_at) values ('u1', 89, ?)", (ahora,))
    con.commit()
    con.close()
    return EditorDeportistas(ruta, tmp_path / "logs")


def _fila(ed, q, args=()):
    con = sqlite3.connect(ed.ruta)
    try:
        return con.execute(q, args).fetchone()
    finally:
        con.close()


def test_cambia_nombre_con_copia_y_registro(editor):
    r = editor.guardar("u1", {"nombre": " Kathy ", "apellido": "Chavez"})
    assert r.cambios == {"nombre": ("KathyLIKA1", "Kathy"), "apellido": ("C", "Chavez")}
    assert _fila(editor, "select first_name, last_name, password_hash from accounts where user_id='u1'") == (
        "Kathy", "Chavez", "HASH")
    assert _fila(editor, "select display_name from users where id='u1'") == ("Kathy Chavez",)
    # La copia previa conserva el dato anterior.
    viejo = sqlite3.connect(r.copia).execute("select first_name from accounts where user_id='u1'").fetchone()
    assert viejo == ("KathyLIKA1",) and r.copia.parent.name == "copias_panel"
    log = editor.registro.read_text(encoding="utf-8")
    assert "u1\tnombre\t'KathyLIKA1' -> 'Kathy'" in log


def test_sin_cambios_no_copia(editor):
    actual = editor.leer("u1")
    r = editor.guardar("u1", {c: ("" if v is None else str(v)) for c, v in actual.items() if c != "cuenta"})
    assert r.cambios == {} and r.copia is None and not editor.copias.exists()


def test_perfil_peso_y_telefono(editor):
    editor.guardar("u1", {"telefono": "099 180 9598", "estatura": "165,5", "peso": "88", "sexo": "f",
                          "modalidad": "EQUIPADO", "nacimiento": "2004-05-02"})
    assert _fila(editor, "select phone from accounts where user_id='u1'") == ("0991809598",)
    assert _fila(editor, "select height_cm, modality, sex, birth_date from competition_profiles where user_id='u1'") == (
        165.5, "equipado", "F", "2004-05-02")
    # Corrige el último peso, no crea un pesaje nuevo.
    assert _fila(editor, "select count(*), max(weight_kg) from bodyweights where user_id='u1'") == (1, 88.0)


def test_validaciones(editor):
    with pytest.raises(ErrorEdicion, match="otra cuenta"):
        editor.guardar("u1", {"correo": "OTRO@example.com"})
    with pytest.raises(ErrorEdicion):
        editor.guardar("u1", {"nombre": "  "})
    with pytest.raises(ErrorEdicion):
        normalizar("estatura", "300")
    with pytest.raises(ErrorEdicion):
        normalizar("telefono", "abc")
    with pytest.raises(ErrorEdicion):
        normalizar("nacimiento", date.today().isoformat())
    assert normalizar("telefono", "") is None
    # Un error no deja nada a medias.
    assert _fila(editor, "select first_name, email from accounts where user_id='u1'") == ("KathyLIKA1", "kathy@example.com")


def test_perfil_faltante_exige_datos_basicos(editor):
    with pytest.raises(ErrorEdicion, match="no tiene perfil"):
        editor.guardar("u2", {"club": "UTN"})
    editor.guardar("u2", {"club": "UTN", "sexo": "M", "nacimiento": "2000-01-01", "estatura": "175"})
    assert _fila(editor, "select club, modality from competition_profiles where user_id='u2'") == ("UTN", "raw")


def test_usuario_local_solo_nombre(editor):
    assert editor.leer("u0") == {"cuenta": False, "nombre": "Usuario local"}
    r = editor.guardar("u0", {"nombre": "Sesiones sin cuenta", "correo": "x@example.com"})
    assert list(r.cambios) == ["nombre"]
    assert _fila(editor, "select display_name from users where id='u0'") == ("Sesiones sin cuenta",)
