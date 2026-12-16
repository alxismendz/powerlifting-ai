"""Pruebas del panel: lectura de la base (con el esquema real del servidor) y del sistema."""
import json
import sqlite3
import sys
from datetime import datetime, timedelta, timezone
from pathlib import Path

import pytest

RAIZ = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(RAIZ / "backend"))
sys.path.insert(0, str(RAIZ))

from desktop.panel import sistema  # noqa: E402
from desktop.panel.datos import BaseDatos, hora_local, parse_fecha, senal_grabada  # noqa: E402


@pytest.fixture
def base(tmp_path):
    from app.database.models import Base  # esquema real del servidor
    from sqlalchemy import create_engine

    ruta = tmp_path / "prueba.db"
    Base.metadata.create_all(create_engine(f"sqlite:///{ruta.as_posix()}"))
    ahora = datetime.now(timezone.utc).replace(tzinfo=None)
    resumen = {"repetitions": 5, "counter_status": "experimental", "detection_rate": 0.9,
               "rules_summary": {"squat_lockout_end": {"cumple": 4, "no_cumple": 1}},
               "diagnostics": {"received_fps": 7.5, "phone_jpeg_conversion_ms_mean": 60.0,
                               "phone_round_trip_ms_mean": 30.0, "timing_ms_mean": {"total": 14.0}}}
    con = sqlite3.connect(ruta)
    con.execute("insert into users (id, display_name, created_at) values ('u1', 'Usuario local', ?)", (str(ahora),))
    con.execute("insert into devices (id, platform, model, app_version, last_seen) values "
                "('android-1', 'android', 'Redmi 13', '0.2.0', ?)", (str(ahora),))
    con.execute("insert into training_sessions (id, user_id, device_id, exercise, pose_backend, model_name, model_version,"
                " started_at, ended_at, frames, mean_inference_ms, summary, recording_path) values "
                "('s1','u1','android-1','squat','mediapipe','full','1',?,?,120,13.0,?,'raw/s1/landmarks.jsonl')",
                (str(ahora - timedelta(minutes=5)), str(ahora - timedelta(minutes=4)), json.dumps(resumen)))
    con.execute("insert into training_sessions (id, user_id, device_id, exercise, pose_backend, model_name, model_version,"
                " started_at, frames) values ('s2','u1','android-1','deadlift','mediapipe','full','1',?,10)",
                (str(ahora - timedelta(seconds=20)),))
    con.execute('insert into repetitions (session_id, "index", start_t, end_t, features, rules) values '
                "('s1', 1, 10.0, 12.0, ?, ?)",
                (json.dumps({"duration_s": 2.0}), json.dumps([{"rule_id": "squat_lockout_end", "status": "no_cumple",
                                                               "value": 161.7, "threshold": 165}])))
    con.commit()
    con.close()
    return BaseDatos(ruta)


def test_sesiones_y_resumen(base):
    ses = base.sesiones()
    assert [s.id for s in ses] == ["s2", "s1"]
    s1 = next(s for s in ses if s.id == "s1")
    assert (s1.repeticiones, s1.no_cumple, s1.fps, s1.servidor_ms, s1.dispositivo) == (5, 1, 7.5, 14.0, "Redmi 13")
    assert not s1.activa and s1.duracion_s == pytest.approx(60, abs=1)
    r = base.resumen()
    assert r["total"] == 2 and [s.id for s in r["activas"]] == ["s2"]
    assert r["repeticiones_hoy"] >= 5 or r["hoy"] >= 1
    assert [s.id for s in base.sesiones(ejercicio="deadlift")] == ["s2"]
    assert next(s for s in ses if s.id == "s2").conteo == "en curso"


def test_repeticiones_deportistas_y_dispositivos(base):
    reps = base.repeticiones("s1")
    assert reps[0]["reglas"][0]["status"] == "no_cumple"
    dep = base.deportistas()
    assert dep[0]["sesiones"] == 2 and dep[0]["repeticiones"] == 5
    assert dep[0]["por_ejercicio"] == {"squat": 1, "deadlift": 1}
    assert base.dispositivos()[0]["modelo"] == "Redmi 13"


def test_solo_lectura(base):
    with pytest.raises(sqlite3.OperationalError):
        with base._con() as con:
            con.execute("delete from users")


def test_base_inexistente(tmp_path):
    with pytest.raises(FileNotFoundError):
        BaseDatos(tmp_path / "no.db").sesiones()


def test_senal_grabada(tmp_path):
    f = tmp_path / "raw/s1/landmarks.jsonl"
    f.parent.mkdir(parents=True)
    f.write_text("\n".join(json.dumps({"t": 100 + i * 0.5, "metrics": {"knee_angle": 170 - i}}) for i in range(4)),
                 encoding="utf-8")
    assert senal_grabada(tmp_path, "raw/s1/landmarks.jsonl", "squat") == [(0.0, 170.0), (0.5, 169.0), (1.0, 168.0),
                                                                          (1.5, 167.0)]
    assert senal_grabada(tmp_path, None, "squat") == []


def test_fechas():
    assert parse_fecha("2026-12-02 02:18:22.807075").tzinfo is not None
    assert hora_local(None) == "—"


def test_conexiones_desde_netstat(monkeypatch):
    salida = ("  TCP    0.0.0.0:8000           0.0.0.0:0              LISTENING       4242\n"
              "  TCP    192.168.1.5:8000       192.168.1.8:40000      ESTABLISHED     4242\n"
              "  TCP    127.0.0.1:8000         127.0.0.1:50000        ESTABLISHED     4242\n"
              "  TCP    0.0.0.0:9000           0.0.0.0:0              LISTENING       7\n")

    class R:
        stdout = salida

    monkeypatch.setattr(sistema.subprocess, "run", lambda *a, **k: R())
    assert sistema.conexiones(8000) == (4242, ["192.168.1.8"])


@pytest.mark.skipif(not sistema.ES_WINDOWS, reason="solo Windows")
def test_recursos_en_windows():
    m = sistema.MonitorRecursos()
    m.leer(None)
    s = m.leer(None)
    assert s.ram_sistema is not None and 0 <= s.ram_sistema <= 100
    assert s.cpu_sistema is None or 0 <= s.cpu_sistema <= 100


def test_deportistas_con_cuenta(base, tmp_path):
    con = sqlite3.connect(base.ruta if hasattr(base, "ruta") else tmp_path / "prueba.db")
    ahora = str(datetime.now(timezone.utc).replace(tzinfo=None))
    con.execute("insert into users (id, display_name, email, created_at) values ('u2', 'Ana Pérez', 'ana@x.com', ?)",
                (ahora,))
    con.execute("insert into accounts (user_id, first_name, last_name, email, phone, password_hash, role,"
                " email_verified_at, consent_version, consent_at, research_consent, failed_logins, created_at)"
                " values ('u2','Ana','Pérez','ana@x.com','+593991234567','$argon2id$secreto','athlete',?,"
                " 'v1',?,0,0,?)", (ahora, ahora, ahora))
    con.execute("insert into competition_profiles (user_id, birth_date, sex, height_cm, modality, updated_at)"
                " values ('u2','2000-05-10','F',162,'raw',?)", (ahora,))
    con.execute("insert into bodyweights (user_id, weight_kg, measured_at) values ('u2', 63.5, '2026-12-01 10:00:00')")
    con.execute("insert into bodyweights (user_id, weight_kg, measured_at) values ('u2', 64.0, '2026-12-05 10:00:00')")
    con.execute("insert into training_sessions (id, user_id, exercise, pose_backend, model_name, model_version,"
                " started_at, frames) values ('s3','u2','bench_press','mediapipe','full','1',?,5)", (ahora,))
    con.commit()
    con.close()
    dep = {d["nombre"]: d for d in base.deportistas()}
    ana, local = dep["Ana Pérez"], dep["Usuario local"]
    assert (ana["correo"], ana["sexo"], ana["peso"], ana["estatura"], ana["sesiones"]) == (
        "ana@x.com", "Femenino", 64.0, 162, 1)
    assert ana["edad"] >= 26 and ana["verificado"] and ana["modalidad"] == "Raw"
    assert ana["cuenta"] and not local["cuenta"] and local["correo"] is None
    assert "argon2" not in str(ana) and "secreto" not in str(ana)


def test_deportistas_en_base_antigua_sin_perfiles(tmp_path):
    ruta = tmp_path / "antigua.db"
    con = sqlite3.connect(ruta)
    con.execute("create table users (id text primary key, display_name text, email text, created_at text)")
    con.execute("create table training_sessions (id text primary key, user_id text, exercise text, started_at text,"
                " summary text)")
    con.execute("insert into users values ('u1', 'Usuario local', null, '2026-12-01 10:00:00')")
    con.commit()
    con.close()
    dep = BaseDatos(ruta).deportistas()
    assert dep[0]["nombre"] == "Usuario local" and dep[0]["correo"] is None and dep[0]["sesiones"] == 0


def test_progreso_lee_la_base_y_exporta(base, tmp_path):
    from desktop.panel import progreso

    ses = base.sesiones_de_usuario("u1")
    assert [s["id"] for s in ses] == ["s1", "s2"]
    assert ses[0]["repetitions"][0]["rules"][0]["rule_id"] == "squat_lockout_end"
    inf = progreso.informe(base, "u1")
    assert set(inf["ejercicios"]) == {"squat", "deadlift"}
    # Una repetición no alcanza el mínimo: sin tendencia y el texto lo dice.
    assert "Sin tendencia" in progreso.texto_resumen(inf["ejercicios"]["squat"])
    archivos = progreso.exportar(inf, "Usuario local", tmp_path / "informes")
    nombres = {a.name for a in archivos}
    assert {"progreso_squat.png", "sesiones_squat.csv", "resumen.txt"} <= nombres
    assert all(a.stat().st_size > 0 for a in archivos)


def test_vista_de_la_sesion_en_el_nombre_y_la_senal(tmp_path):
    """Vistas de cámara (2026-12-16): la vista nueva se nombra y su señal se grafica."""
    from desktop.panel.datos import Sesion, senal_de

    def ses(ejercicio, resumen):
        return Sesion(id="x", ejercicio=ejercicio, inicio=None, fin=None, fotogramas=0, dispositivo="",
                      usuario="", repeticiones=None, conteo="", fps=None, deteccion=None, jpeg_ms=None,
                      ida_vuelta_ms=None, servidor_ms=None, no_cumple=0, grabacion=None, resumen=resumen)

    assert ses("squat", {}).nombre_ejercicio == "Sentadilla"  # sesiones antiguas: sin vista
    assert ses("squat", {"view": "lateral"}).nombre_ejercicio == "Sentadilla"
    assert ses("squat", {"view": "frontal"}).nombre_ejercicio == "Sentadilla (de frente)"
    assert ses("bench_press", {"view": "lateral"}).vista == "lateral"
    assert senal_de("deadlift", "frontal") == "hip_height" and senal_de("deadlift", "lateral") == "hip_angle"
    f = tmp_path / "landmarks.jsonl"
    f.write_text(json.dumps({"t": 1.0, "metrics": {"hip_height": 2.0}}) + "\n", encoding="utf-8")
    assert senal_grabada(tmp_path, "landmarks.jsonl", "squat", "frontal") == [(0.0, 2.0)]
