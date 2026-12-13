"""Peso por sesión: resumen, validación, privacidad e informe de progreso."""
from __future__ import annotations

from datetime import datetime, timezone

import pytest
from fastapi.testclient import TestClient

from app.core.config import get_settings
from app.main import app
from core.cargas import MAX_REPS_1RM, resumir_cargas, rm_estimado
from tests.test_auth import ADMIN, _auth, _register_and_verify, _stream_one


def test_rm_estimado_epley():
    assert rm_estimado(100, 1) == 100
    assert rm_estimado(100, 5) == pytest.approx(116.7)
    assert rm_estimado(100, MAX_REPS_1RM + 1) is None
    assert rm_estimado(100, None) is None and rm_estimado(100, 0) is None


def _s(sid, ej, kg, reps, dia):
    return {"session_id": sid, "exercise": ej, "weight_kg": kg, "reps": reps,
            "started_at": datetime(2026, 12, dia, 15, tzinfo=timezone.utc)}


def test_resumen_por_dia_y_ejercicio():
    r = resumir_cargas([
        _s("a", "squat", 100, 5, 1), _s("b", "squat", 110, 2, 1), _s("c", "squat", 105, 5, 8),
        _s("d", "deadlift", 150, 12, 2), _s("e", "deadlift", 140, None, 3),
    ])["ejercicios"]
    sq = r["squat"]
    assert [d["fecha"] for d in sq["dias"]] == ["2026-12-01", "2026-12-08"]
    d1 = sq["dias"][0]
    assert d1["carga_max"] == 110 and d1["volumen"] == 720 and d1["sesiones"] == 2
    assert d1["rm_estimado"] == pytest.approx(117.3)  # 110 × (1 + 2/30) > 100 × (1 + 5/30)
    assert sq["mejor_carga"] == {"kg": 110, "fecha": "2026-12-01"}
    assert sq["cambio_carga_max"] == -5 and sq["sesiones_con_peso"] == 3
    # 12 repeticiones o sin repeticiones: sin 1RM estimado.
    assert r["deadlift"]["mejor_rm_estimado"] is None


@pytest.fixture
def client(monkeypatch):
    s = get_settings()
    monkeypatch.setattr(s, "auth_mode", "users")
    monkeypatch.setattr(s, "admin_emails", [ADMIN])
    with TestClient(app) as c:
        yield c


def _login(client, email):
    r = client.post("/api/v1/auth/login", json={"email": email, "password": "clave segura 2026"})
    return r.json() if r.status_code == 200 else _register_and_verify(client, email)


def test_api_peso_por_sesion(client, jpeg_bytes):
    a = _login(client, "cargas.a@example.com")
    b = _login(client, "cargas.b@example.com")
    admin = _login(client, ADMIN)
    sid = _stream_one(client, a, jpeg_bytes)
    url = f"/api/v1/sessions/{sid}/load"
    assert client.get(f"/api/v1/sessions/{sid}", headers=_auth(a)).json()["load"] is None

    assert client.put(url, json={"weight_kg": 100}).status_code == 401
    assert client.put(url, json={"weight_kg": 100}, headers=_auth(b)).status_code == 404
    r = client.put(url, json={"weight_kg": 100, "reps": 5, "rpe": 8, "notes": " "}, headers=_auth(a))
    assert r.status_code == 200, r.text
    assert r.json() == {"weight_kg": 100, "reps": 5, "reps_corregidas": True, "rpe": 8, "notes": None,
                        "rm_estimado": pytest.approx(116.7)}
    # Corregir: sin reps vuelve a usar las contadas por la sesión.
    r = client.put(url, json={"weight_kg": 102.5}, headers=_auth(a)).json()
    assert r["weight_kg"] == 102.5 and not r["reps_corregidas"]

    lista = client.get("/api/v1/sessions", headers=_auth(a)).json()
    assert next(s for s in lista if s["id"] == sid)["load"]["weight_kg"] == 102.5
    assert client.get(f"/api/v1/sessions/{sid}", headers=_auth(a)).json()["load"]["weight_kg"] == 102.5

    # El administrador también puede anotar (p. ej. el entrenador).
    client.put(url, json={"weight_kg": 110, "reps": 3}, headers=_auth(admin))
    prog = client.get("/api/v1/progress", headers=_auth(a)).json()
    sq = prog["cargas"]["ejercicios"]["squat"]
    assert sq["mejor_carga"]["kg"] == 110 and sq["mejor_rm_estimado"]["kg"] == pytest.approx(121.0)
    assert client.get("/api/v1/progress", headers=_auth(b)).json()["cargas"]["ejercicios"] == {}

    assert client.delete(url, headers=_auth(b)).status_code == 404
    assert client.delete(url, headers=_auth(a)).status_code == 200
    assert client.get(f"/api/v1/sessions/{sid}", headers=_auth(a)).json()["load"] is None


@pytest.mark.parametrize("cuerpo", [{"weight_kg": 0}, {"weight_kg": 900}, {"weight_kg": 80, "reps": 0},
                                    {"weight_kg": 80, "rpe": 11}, {}])
def test_api_validacion(client, jpeg_bytes, cuerpo):
    a = _login(client, "cargas.c@example.com")
    sid = _stream_one(client, a, jpeg_bytes)
    assert client.put(f"/api/v1/sessions/{sid}/load", json=cuerpo, headers=_auth(a)).status_code == 422


def test_eliminar_cuenta_borra_los_pesos(client, jpeg_bytes):
    a = _login(client, "cargas.d@example.com")
    sid = _stream_one(client, a, jpeg_bytes)
    client.put(f"/api/v1/sessions/{sid}/load", json={"weight_kg": 60}, headers=_auth(a))
    r = client.request("DELETE", "/api/v1/auth/me", json={"password": "clave segura 2026"}, headers=_auth(a))
    assert r.status_code == 200
    from app.database.models import SessionLoad
    from app.database.session import SessionLocal
    with SessionLocal() as db:
        assert db.get(SessionLoad, sid) is None
