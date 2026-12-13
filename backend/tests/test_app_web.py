"""Aplicación web (iPhone y otros navegadores): archivos y acceso al WebSocket."""
from __future__ import annotations

import pytest
from starlette.websockets import WebSocketDisconnect

from app.api.protocol import pack_frame
from app.api.web import WEB_DIR
from app.api.ws_stream import WEB_SUBPROTOCOL
from tests.test_auth import _auth, _register_and_verify, client  # noqa: F401  (fixture)


def test_pagina_web_se_sirve_con_cabeceras(client):  # noqa: F811
    assert (WEB_DIR / "index.html").is_file()
    r = client.get("/", follow_redirects=False)
    assert r.status_code in (302, 307) and r.headers["location"] == "/web/"
    r = client.get("/web/")
    assert r.status_code == 200 and "Powerlifting AI" in r.text
    assert r.headers["cache-control"] == "no-cache"
    assert "frame-ancestors 'none'" in r.headers["content-security-policy"]
    assert client.get("/web/app.js").status_code == 200
    # La API sigue igual.
    assert client.get("/api/v1/health").status_code == 200


def test_websocket_con_subprotocolo(client, jpeg_bytes):  # noqa: F811
    tokens = _register_and_verify(client, "iphone@example.com")
    protocolos = [WEB_SUBPROTOCOL, f"auth.{tokens['access_token']}"]
    with client.websocket_connect("/ws/v1/stream", subprotocols=protocolos) as ws:
        assert ws.accepted_subprotocol == WEB_SUBPROTOCOL
        ws.send_json({"type": "start", "exercise": "squat",
                      "client": {"device_id": "web-prueba", "platform": "web"}})
        ready = ws.receive_json()
        assert ready["type"] == "ready"
        ws.send_bytes(pack_frame({"seq": 0, "ts": 0}, jpeg_bytes))
        assert ws.receive_json()["type"] == "pose"
        ws.send_json({"type": "stop"})
        assert ws.receive_json()["type"] == "summary"
    lista = client.get("/api/v1/sessions", headers=_auth(tokens)).json()
    assert [s["id"] for s in lista] == [ready["session_id"]]


def test_websocket_subprotocolo_con_token_invalido(client):  # noqa: F811
    with pytest.raises(WebSocketDisconnect):
        with client.websocket_connect("/ws/v1/stream", subprotocols=[WEB_SUBPROTOCOL, "auth.falso"]) as ws:
            ws.receive_json()
    with pytest.raises(WebSocketDisconnect):
        with client.websocket_connect("/ws/v1/stream", subprotocols=[WEB_SUBPROTOCOL]) as ws:
            ws.receive_json()
