import pytest
from fastapi.testclient import TestClient

from app.api.protocol import ProtocolError, pack_frame, unpack_frame
from app.main import app


@pytest.fixture(scope="module")
def client():
    with TestClient(app) as c:
        yield c


def test_protocol_roundtrip(jpeg_bytes):
    data = pack_frame({"seq": 3, "ts": 1000, "rotation": 90}, jpeg_bytes)
    h, j = unpack_frame(data)
    assert h.seq == 3 and h.rotation == 90 and j == jpeg_bytes
    with pytest.raises(ProtocolError):
        unpack_frame(b"\x00\x00\x00\x05abc")


def test_health_and_info(client):
    r = client.get("/api/v1/health").json()
    assert r["status"] == "ok" and r["pose_backend"] == "fake" and r["model"]["ready"]
    assert client.get("/api/v1/info").json()["ws_path"] == "/ws/v1/stream"
    assert len(client.get("/api/v1/exercises").json()) == 3


def test_stream_end_to_end(client, jpeg_bytes):
    with client.websocket_connect("/ws/v1/stream") as ws:
        ws.send_json({"type": "start", "exercise": "squat", "client": {"device_id": "test-phone"}})
        ready = ws.receive_json()
        assert ready["type"] == "ready" and "right_knee" in ready["skeleton"]
        for i in range(5):
            ws.send_bytes(pack_frame({"seq": i, "ts": i * 33, "rotation": 90, "conv_ms": 8.0, "rtt_ms": 100.0,
                                      "lost": 0, "stale": i},
                                     jpeg_bytes))
            msg = ws.receive_json()
            assert msg["type"] == "pose" and msg["seq"] == i and msg["detected"]
            # imagen 640x480 girada 90° -> 480x640
            assert msg["image"] == {"w": 480, "h": 640}
            assert "knee_angle" in msg["metrics"]
        ws.send_bytes(b"basura")
        assert ws.receive_json()["code"] == "bad_frame"
        ws.send_json({"type": "ping", "ts": 1})
        assert ws.receive_json()["type"] == "pong"
        ws.send_json({"type": "stop"})
        summary = ws.receive_json()
        assert summary["type"] == "summary" and summary["frames_received"] == 5
        session_id = ready["session_id"]
    detail = client.get(f"/api/v1/sessions/{session_id}").json()
    assert detail["exercise"] == "squat" and detail["frames"] == 5
    # El diagnóstico queda guardado con la sesión (verificable sin ver el teléfono).
    d = detail["summary"]["diagnostics"]
    assert d["frames"] == 5 and d["rotations"] == {"90": 5}
    assert d["input_sizes"] == {"640x480": 5} and d["processed_sizes"] == {"480x640": 5}
    assert d["pose_rate"] == 1.0 and d["timing_ms_mean"]["inference"] is not None
    assert d["joints"]["right_knee"]["seen_rate"] == 1.0
    assert d["phone_jpeg_conversion_ms_mean"] == 8.0 and d["phone_round_trip_ms_mean"] == 100.0
    assert d["phone_lost_frames"] == 0 and d["phone_stale_dropped_frames"] == 4


def test_stream_with_frontal_view(client, jpeg_bytes):
    with client.websocket_connect("/ws/v1/stream") as ws:
        ws.send_json({"type": "start", "exercise": "squat", "view": "frontal",
                      "client": {"device_id": "test-phone"}})
        ready = ws.receive_json()
        assert ready["type"] == "ready" and ready["view"] == "frontal"
        ws.send_bytes(pack_frame({"seq": 0, "ts": 0, "rotation": 90}, jpeg_bytes))
        # El esqueleto simulado es de perfil: de frente no hay ángulo de rodilla.
        assert "knee_angle" not in ws.receive_json()["metrics"]
        ws.send_json({"type": "stop"})
        ws.receive_json()
    sesiones = client.get("/api/v1/sessions").json()
    assert sesiones[0]["view"] == "frontal"
    # Sin vista: la predeterminada del ejercicio (clientes anteriores).
    with client.websocket_connect("/ws/v1/stream") as ws:
        ws.send_json({"type": "start", "exercise": "bench_press"})
        assert ws.receive_json()["view"] == "frontal"
    with client.websocket_connect("/ws/v1/stream") as ws:
        ws.send_json({"type": "start", "exercise": "squat", "view": "cenital"})
        assert ws.receive_json()["code"] == "bad_start"


def test_bad_start_message(client):
    with client.websocket_connect("/ws/v1/stream") as ws:
        ws.send_json({"type": "start", "exercise": "curl_biceps"})
        assert ws.receive_json()["code"] == "bad_start"



def test_close_after_client_disconnect_is_silent(client):
    """Sesión real 2026-12-01: ws.close() lanzó WebSocketDisconnect porque el
    teléfono ya se había desconectado. El handler debe terminar sin excepción."""
    import asyncio

    from fastapi import WebSocketDisconnect

    from app.api.ws_stream import stream

    class ClientAlreadyGone:
        client = None

        def __init__(self):
            self.sent, self.close_calls = [], 0

        async def accept(self):
            pass

        async def receive_text(self):
            return "no-es-json"

        async def send_json(self, data):
            self.sent.append(data)

        async def close(self, code=1000, reason=None):
            self.close_calls += 1
            raise WebSocketDisconnect(code=1006)

    ws = ClientAlreadyGone()
    asyncio.run(stream(ws, token=None))  # no debe propagar WebSocketDisconnect
    assert ws.sent[0]["code"] == "bad_start" and ws.close_calls == 1
