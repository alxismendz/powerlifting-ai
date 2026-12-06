"""Deportistas: registro, inicio de sesión, perfil y sesiones propias."""
import time
import uuid

import pytest
from fastapi.testclient import TestClient

from app.api import routes_auth
from app.api.protocol import pack_frame
from app.core.passwords import hash_password, verify_password
from app.main import app


@pytest.fixture(scope="module")
def client():
    with TestClient(app) as c:
        yield c


def _nuevo(client, **extra):
    user = f"dep_{uuid.uuid4().hex[:8]}"
    body = {"username": user, "password": "secreta1", "display_name": "Ana Pérez", "consent": True,
            "sex": "F", "body_weight_kg": 63.5, "weight_class": "63", "birth_year": 2000, **extra}
    r = client.post("/api/v1/auth/register", json=body)
    return user, r


def _auth(token):
    return {"Authorization": f"Bearer {token}"}


def test_contrasenas_con_sal_y_verificacion():
    a, b = hash_password("abc12345"), hash_password("abc12345")
    assert a != b and a.startswith("scrypt$") and "abc12345" not in a
    assert verify_password("abc12345", a) and not verify_password("otra", a)
    assert not verify_password("abc12345", "basura")


def test_registro_login_y_perfil(client):
    user, r = _nuevo(client)
    assert r.status_code == 201
    token = r.json()["token"]
    ath = r.json()["athlete"]
    assert ath["username"] == user and ath["display_name"] == "Ana Pérez" and ath["sessions"] == 0
    assert "password" not in str(ath) and "hash" not in str(ath)
    me = client.get("/api/v1/me", headers=_auth(token)).json()
    assert me["sex"] == "F" and me["body_weight_kg"] == 63.5
    r = client.post("/api/v1/auth/login", json={"username": user.upper(), "password": "secreta1"})
    assert r.status_code == 200 and r.json()["token"] != token


def test_registro_valida_datos(client):
    user, r = _nuevo(client)
    assert client.post("/api/v1/auth/register", json={"username": user, "password": "secreta1",
                       "display_name": "Otra", "consent": True}).status_code == 409
    assert _nuevo(client, consent=False)[1].status_code == 422
    assert _nuevo(client, password="123")[1].status_code == 422
    assert _nuevo(client, username="A B")[1].status_code == 422
    assert _nuevo(client, sex="X")[1].status_code == 422


def test_sin_token_o_con_token_invalido_no_hay_acceso(client):
    assert client.get("/api/v1/me").status_code == 401
    assert client.get("/api/v1/me", headers=_auth("falso")).status_code == 401
    assert client.get("/api/v1/me/sessions").status_code == 401


def test_login_incorrecto_y_bloqueo_por_intentos(client):
    user, _ = _nuevo(client)
    routes_auth._fails.clear()
    for _ in range(5):
        assert client.post("/api/v1/auth/login", json={"username": user, "password": "mala123"}).status_code == 401
    r = client.post("/api/v1/auth/login", json={"username": user, "password": "secreta1"})
    assert r.status_code == 429
    routes_auth._fails.clear()
    assert client.post("/api/v1/auth/login", json={"username": "noexiste", "password": "x"}).status_code == 401


def test_actualizar_perfil_y_contrasena(client):
    user, r = _nuevo(client)
    token = r.json()["token"]
    out = client.put("/api/v1/me", headers=_auth(token), json={"body_weight_kg": 66.0, "display_name": "Ana P."})
    assert out.json()["body_weight_kg"] == 66.0 and out.json()["display_name"] == "Ana P."
    bad = client.put("/api/v1/me", headers=_auth(token), json={"password": "nueva123", "current_password": "mal"})
    assert bad.status_code == 403
    ok = client.put("/api/v1/me", headers=_auth(token), json={"password": "nueva123", "current_password": "secreta1"})
    assert ok.status_code == 200 and "token" in ok.json()
    assert client.get("/api/v1/me", headers=_auth(token)).status_code == 401  # token anterior anulado
    assert client.get("/api/v1/me", headers=_auth(ok.json()["token"])).status_code == 200
    assert client.post("/api/v1/auth/login", json={"username": user, "password": "nueva123"}).status_code == 200


def test_cerrar_sesion_anula_el_token(client):
    _, r = _nuevo(client)
    token = r.json()["token"]
    assert client.post("/api/v1/auth/logout", headers=_auth(token)).status_code == 204
    assert client.get("/api/v1/me", headers=_auth(token)).status_code == 401


def _sesion(client, jpeg, **start):
    # El servidor libera el cupo de la sesión anterior al terminar de guardarla
    # (justo después de que el cliente cierre): si aún está "ocupado", se espera.
    for _ in range(50):
        r = _sesion_una(client, jpeg, **start)
        if r.get("code") != "busy":
            return r
        time.sleep(0.05)
    return r


def _sesion_una(client, jpeg, **start):
    with client.websocket_connect("/ws/v1/stream") as ws:
        ws.send_json({"type": "start", "exercise": "squat", "client": {"device_id": "t"}, **start})
        first = ws.receive_json()
        if first["type"] != "ready":
            return first
        ws.send_bytes(pack_frame({"seq": 0, "ts": 0, "rotation": 0}, jpeg))
        ws.receive_json()
        ws.send_json({"type": "stop"})
        ws.receive_json()
        return first


def test_sesiones_quedan_a_nombre_del_deportista(client, jpeg_bytes):
    _, r1 = _nuevo(client)
    _, r2 = _nuevo(client)
    t1, t2 = r1.json()["token"], r2.json()["token"]
    sid = _sesion(client, jpeg_bytes, auth_token=t1)["session_id"]
    mias = client.get("/api/v1/me/sessions", headers=_auth(t1)).json()
    assert [s["id"] for s in mias] == [sid]
    assert client.get("/api/v1/me/sessions", headers=_auth(t2)).json() == []
    assert client.get(f"/api/v1/me/sessions/{sid}", headers=_auth(t1)).json()["frames"] == 1
    assert client.get(f"/api/v1/me/sessions/{sid}", headers=_auth(t2)).status_code == 404
    assert client.get("/api/v1/me", headers=_auth(t1)).json()["sessions"] == 1


def test_token_invalido_en_el_stream_y_sesion_sin_cuenta(client, jpeg_bytes):
    err = _sesion(client, jpeg_bytes, auth_token="falso")
    assert err["type"] == "error" and err["code"] == "unauthorized"
    anon = _sesion(client, jpeg_bytes)  # compatible: sin cuenta, usuario local
    assert anon["type"] == "ready"
