"""Registro de pesos: resumen, validación y privacidad por cuenta."""
from __future__ import annotations

from datetime import date, timedelta

import pytest
from fastapi.testclient import TestClient

from app.core.config import get_settings
from app.main import app
from core.cargas import MAX_REPS_1RM, resumir_cargas, rm_estimado
from tests.test_auth import ADMIN, _auth, _register_and_verify


def test_rm_estimado_epley():
    assert rm_estimado(100, 1) == 100
    assert rm_estimado(100, 5) == pytest.approx(116.7)
    assert rm_estimado(100, MAX_REPS_1RM + 1) is None


def test_resumen_por_dia_y_ejercicio():
    regs = [
        {"exercise": "squat", "weight_kg": 100, "sets": 3, "reps": 5, "trained_on": date(2026, 12, 1)},
        {"exercise": "squat", "weight_kg": 110, "sets": 1, "reps": 2, "trained_on": date(2026, 12, 1)},
        {"exercise": "squat", "weight_kg": 105, "sets": 5, "reps": 5, "trained_on": date(2026, 12, 8)},
        {"exercise": "deadlift", "weight_kg": 150, "sets": 1, "reps": 12, "trained_on": date(2026, 12, 2)},
    ]
    r = resumir_cargas(regs)["ejercicios"]
    sq = r["squat"]
    assert [d["fecha"] for d in sq["dias"]] == ["2026-12-01", "2026-12-08"]
    d1 = sq["dias"][0]
    assert d1["carga_max"] == 110 and d1["volumen"] == 1720 and d1["series"] == 4
    assert d1["rm_estimado"] == pytest.approx(117.3)  # 110 × (1 + 2/30) > 100 × (1 + 5/30)
    assert sq["mejor_carga"] == {"kg": 110, "fecha": "2026-12-01"}
    assert sq["cambio_carga_max"] == -5
    # Más de 10 repeticiones: sin 1RM estimado.
    assert r["deadlift"]["mejor_rm_estimado"] is None and r["deadlift"]["cambio_carga_max"] is None


@pytest.fixture
def client(monkeypatch):
    s = get_settings()
    monkeypatch.setattr(s, "auth_mode", "users")
    monkeypatch.setattr(s, "admin_emails", [ADMIN])
    with TestClient(app) as c:
        yield c


def _carga(**over) -> dict:
    d = {"exercise": "bench_press", "weight_kg": 80, "sets": 3, "reps": 5,
         "trained_on": date.today().isoformat(), "rpe": 8}
    d.update(over)
    return d


def _login(client, email):
    r = client.post("/api/v1/auth/login", json={"email": email, "password": "clave segura 2026"})
    return r.json() if r.status_code == 200 else _register_and_verify(client, email)


def test_api_registro_privado(client):
    a = _login(client, "cargas.a@example.com")
    b = _login(client, "cargas.b@example.com")
    admin = _login(client, ADMIN)
    assert client.get("/api/v1/loads").status_code == 401

    r = client.post("/api/v1/loads", json=_carga(), headers=_auth(a))
    assert r.status_code == 201, r.text
    assert r.json()["rm_estimado"] == pytest.approx(93.3)
    client.post("/api/v1/loads", json=_carga(weight_kg=85, notes="  "), headers=_auth(a))

    mio = client.get("/api/v1/loads/summary", headers=_auth(a)).json()
    assert mio["ejercicios"]["bench_press"]["mejor_carga"]["kg"] == 85
    uid_a = mio["user_id"]
    assert client.get("/api/v1/loads", headers=_auth(b)).json() == []
    assert client.get(f"/api/v1/loads?user_id={uid_a}", headers=_auth(b)).status_code == 403
    assert len(client.get(f"/api/v1/loads?user_id={uid_a}", headers=_auth(admin)).json()) == 2

    load_id = r.json()["id"]
    assert client.delete(f"/api/v1/loads/{load_id}", headers=_auth(b)).status_code == 404
    assert client.delete(f"/api/v1/loads/{load_id}", headers=_auth(a)).status_code == 200
    assert len(client.get("/api/v1/loads", headers=_auth(a)).json()) == 1


@pytest.mark.parametrize("over", [
    {"weight_kg": 0}, {"weight_kg": 900}, {"reps": 0}, {"sets": 30}, {"rpe": 11},
    {"exercise": "curl"}, {"trained_on": (date.today() + timedelta(days=5)).isoformat()},
])
def test_api_validacion(client, over):
    a = _login(client, "cargas.c@example.com")
    assert client.post("/api/v1/loads", json=_carga(**over), headers=_auth(a)).status_code == 422


def test_eliminar_cuenta_borra_el_registro(client):
    a = _login(client, "cargas.d@example.com")
    client.post("/api/v1/loads", json=_carga(), headers=_auth(a))
    uid = client.get("/api/v1/loads/summary", headers=_auth(a)).json()["user_id"]
    r = client.request("DELETE", "/api/v1/auth/me", json={"password": "clave segura 2026"}, headers=_auth(a))
    assert r.status_code == 200
    from sqlalchemy import select

    from app.database.models import TrainingLoad
    from app.database.session import SessionLocal
    with SessionLocal() as db:
        assert db.scalars(select(TrainingLoad).where(TrainingLoad.user_id == uid)).all() == []
