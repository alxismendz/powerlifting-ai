"""Cuentas de deportistas: registro, verificación, sesión, privacidad y eliminación."""
from __future__ import annotations

from datetime import date

import pytest
from fastapi.testclient import TestClient

from app.api.protocol import pack_frame
from app.core.config import get_settings
from app.main import app
from app.services.email import OUTBOX

ADMIN = "entrenador@example.com"


@pytest.fixture
def client(monkeypatch):
    s = get_settings()
    monkeypatch.setattr(s, "auth_mode", "users")
    monkeypatch.setattr(s, "admin_emails", [ADMIN])
    # Otras pruebas cierran conexiones a la fuerza y pueden dejar el contador
    # de transmisiones activas sin descontar dentro del mismo proceso.
    from app.api import ws_stream
    monkeypatch.setattr(ws_stream, "_active", 0)
    with TestClient(app) as c:
        yield c


def _payload(email: str, **over) -> dict:
    d = {
        "first_name": "Ana", "last_name": "Pérez", "email": email, "phone": "+593 99 123 4567",
        "password": "clave segura 2026", "consent": True,
        "profile": {"birth_date": "2000-05-10", "sex": "F", "height_cm": 162, "modality": "raw"},
        "weight_kg": 63.5,
    }
    d.update(over)
    return d


def _last_code(email: str, purpose: str = "email") -> str:
    return [c for (to, p, c) in OUTBOX if to == email and p == purpose][-1]


def _register_and_verify(client, email: str) -> dict:
    assert client.post("/api/v1/auth/register", json=_payload(email)).status_code == 201
    r = client.post("/api/v1/auth/verify", json={"email": email, "code": _last_code(email)})
    assert r.status_code == 200, r.text
    return r.json()


def _auth(tokens: dict) -> dict:
    return {"Authorization": f"Bearer {tokens['access_token']}"}


def test_register_verify_login_and_profile(client):
    email = "ana@example.com"
    tokens = _register_and_verify(client, email)
    me = client.get("/api/v1/auth/me", headers=_auth(tokens)).json()
    assert me["email"] == email and me["role"] == "athlete" and me["email_verified"]
    assert me["phone"] == "+593991234567" and me["weight_kg"] == 63.5
    assert me["profile"]["sex"] == "F" and me["profile"]["age"] >= 26
    # La contraseña no se guarda en texto.
    from app.database.models import Account
    from app.database.session import SessionLocal
    with SessionLocal() as db:
        acc = db.get(Account, me["id"])
        assert "clave" not in acc.password_hash and acc.password_hash.startswith("$argon2id$")
    # Inicio de sesión normal y token de renovación de un solo uso.
    login = client.post("/api/v1/auth/login", json={"email": email, "password": "clave segura 2026"})
    assert login.status_code == 200
    new = client.post("/api/v1/auth/refresh", json={"refresh_token": login.json()["refresh_token"]})
    assert new.status_code == 200
    again = client.post("/api/v1/auth/refresh", json={"refresh_token": login.json()["refresh_token"]})
    assert again.status_code == 401
    # Peso nuevo queda como historial; el último es el vigente.
    r = client.post("/api/v1/auth/me/weight", json={"weight_kg": 64.2}, headers=_auth(new.json()))
    assert r.json()["weight_kg"] == 64.2


def test_validation_and_consent(client):
    bad = [
        _payload("x@example.com", consent=False),
        _payload("no-es-correo"),
        _payload("y@example.com", password="corta1"),
        _payload("z@example.com", password="sololetrasperolarga"),
        _payload("w@example.com", phone="123"),
        _payload("v@example.com", weight_kg=10),
        _payload("u@example.com", profile={"birth_date": str(date.today()), "sex": "F", "height_cm": 160}),
    ]
    for p in bad:
        assert client.post("/api/v1/auth/register", json=p).status_code == 422, p
    assert client.get("/api/v1/auth/consent").json()["version"]


def test_unverified_cannot_login_and_codes_expire_after_attempts(client):
    email = "bruno@example.com"
    client.post("/api/v1/auth/register", json=_payload(email))
    r = client.post("/api/v1/auth/login", json={"email": email, "password": "clave segura 2026"})
    assert r.status_code == 403
    assert client.post("/api/v1/auth/register", json=_payload(email)).status_code == 409
    for _ in range(get_settings().verification_max_attempts):
        assert client.post("/api/v1/auth/verify", json={"email": email, "code": "000000"}).status_code == 400
    # Agotados los intentos, ni el código correcto sirve: hay que pedir otro.
    code = _last_code(email)
    assert client.post("/api/v1/auth/verify", json={"email": email, "code": code}).status_code == 400
    client.post("/api/v1/auth/resend-code", json={"email": email})
    assert client.post("/api/v1/auth/verify", json={"email": email, "code": _last_code(email)}).status_code == 200


def test_lockout_after_failed_logins(client):
    email = "carla@example.com"
    _register_and_verify(client, email)
    for _ in range(get_settings().max_failed_logins):
        assert client.post("/api/v1/auth/login", json={"email": email, "password": "mala"}).status_code == 401
    r = client.post("/api/v1/auth/login", json={"email": email, "password": "clave segura 2026"})
    assert r.status_code == 429
    unknown = client.post("/api/v1/auth/login", json={"email": "nadie@example.com", "password": "x"})
    assert unknown.status_code == 401


def test_password_reset_revokes_sessions(client):
    email = "dario@example.com"
    tokens = _register_and_verify(client, email)
    client.post("/api/v1/auth/password/forgot", json={"email": email})
    r = client.post("/api/v1/auth/password/reset",
                    json={"email": email, "code": _last_code(email, "reset"), "new_password": "nueva clave 99"})
    assert r.status_code == 200
    assert client.get("/api/v1/auth/me", headers=_auth(tokens)).status_code == 401
    ok = client.post("/api/v1/auth/login", json={"email": email, "password": "nueva clave 99"})
    assert ok.status_code == 200


def _stream_one(client, tokens: dict | None, jpeg: bytes) -> str:
    url = "/ws/v1/stream" + (f"?token={tokens['access_token']}" if tokens else "")
    with client.websocket_connect(url) as ws:
        ws.send_json({"type": "start", "exercise": "squat", "client": {"device_id": "tel-auth"}})
        ready = ws.receive_json()
        assert ready["type"] == "ready", ready
        ws.send_bytes(pack_frame({"seq": 0, "ts": 0}, jpeg))
        ws.receive_json()
        ws.send_json({"type": "stop"})
        ws.receive_json()
        return ready["session_id"]


def test_sessions_are_private_and_admin_sees_all(client, jpeg_bytes):
    a = _register_and_verify(client, "elena@example.com")
    b = _register_and_verify(client, "fabian@example.com")
    admin = _register_and_verify(client, ADMIN)
    # Sin token, el servidor rechaza el análisis.
    from starlette.websockets import WebSocketDisconnect
    with pytest.raises(WebSocketDisconnect):
        _stream_one(client, None, jpeg_bytes)
    sid = _stream_one(client, a, jpeg_bytes)
    assert client.get(f"/api/v1/sessions/{sid}", headers=_auth(a)).status_code == 200
    assert client.get(f"/api/v1/sessions/{sid}", headers=_auth(b)).status_code == 404
    assert all(s["id"] != sid for s in client.get("/api/v1/sessions", headers=_auth(b)).json())
    assert client.get("/api/v1/sessions").status_code == 401
    assert client.get(f"/api/v1/sessions/{sid}", headers=_auth(admin)).status_code == 200
    assert client.get("/api/v1/admin/athletes", headers=_auth(a)).status_code == 403
    athletes = client.get("/api/v1/admin/athletes", headers=_auth(admin)).json()
    elena = next(x for x in athletes if x["email"] == "elena@example.com")
    assert elena["sessions"] == 1 and elena["profile"]["height_cm"] == 162


def test_delete_account_removes_data(client, jpeg_bytes):
    email = "gabriel@example.com"
    tokens = _register_and_verify(client, email)
    sid = _stream_one(client, tokens, jpeg_bytes)
    assert client.request("DELETE", "/api/v1/auth/me", json={"password": "mala"},
                          headers=_auth(tokens)).status_code == 401
    r = client.request("DELETE", "/api/v1/auth/me", json={"password": "clave segura 2026"}, headers=_auth(tokens))
    assert r.status_code == 200
    from app.database.models import TrainingSession
    from app.database.session import SessionLocal
    with SessionLocal() as db:
        assert db.get(TrainingSession, sid) is None
    assert client.post("/api/v1/auth/login", json={"email": email, "password": "clave segura 2026"}).status_code == 401
