"""Cliente de prueba del servidor (sin teléfono).

Envía fotogramas al WebSocket igual que la app móvil y muestra el esqueleto
devuelto. Sirve para comprobar el backend y el modelo antes de usar el celular.

Uso (con el backend en ejecución)::

    python scripts/test_stream_client.py                     # cámara web de la laptop
    python scripts/test_stream_client.py --video sentadilla.mp4
    python scripts/test_stream_client.py --synthetic --frames 60   # sin cámara (motor fake)
    python scripts/test_stream_client.py --host 192.168.1.20 --exercise deadlift
"""
from __future__ import annotations

import argparse
import asyncio
import json
import struct
import time

import cv2
import numpy as np
import websockets


def pack(header: dict, jpeg: bytes) -> bytes:
    h = json.dumps(header).encode()
    return struct.pack(">I", len(h)) + h + jpeg


def draw(frame: np.ndarray, msg: dict, connections: list) -> np.ndarray:
    h, w = frame.shape[:2]
    pts = {k: (int(v[0] * w), int(v[1] * h)) for k, v in msg.get("landmarks", {}).items()}
    for a, b in connections:
        if a in pts and b in pts:
            cv2.line(frame, pts[a], pts[b], (255, 120, 40), 3)
    for p in pts.values():
        cv2.circle(frame, p, 5, (180, 230, 30), -1)
    t = msg.get("timing_ms", {})
    txt = f"reps={msg.get('reps')} fase={msg.get('phase')} inferencia={t.get('inference')}ms"
    cv2.putText(frame, txt, (10, 25), cv2.FONT_HERSHEY_SIMPLEX, 0.6, (255, 255, 255), 2)
    return frame


async def run(a: argparse.Namespace) -> None:
    url = f"ws://{a.host}:{a.port}/ws/v1/stream" + (f"?token={a.token}" if a.token else "")
    cap = None
    if not a.synthetic:
        cap = cv2.VideoCapture(a.video if a.video else 0)
        if not cap.isOpened():
            raise SystemExit("No se pudo abrir la cámara o el video. Use --synthetic para probar sin cámara.")
    async with websockets.connect(url, max_size=2**22) as ws:
        start = {"type": "start", "exercise": a.exercise,
                 "client": {"device_id": "pc-test", "platform": "windows"}}
        if a.view:
            start["view"] = a.view
        await ws.send(json.dumps(start))
        ready = json.loads(await ws.recv())
        print("Servidor:", ready)
        if ready.get("type") != "ready":
            return
        conns = ready.get("connections", [])
        lat: list[float] = []
        t0 = time.time()
        for seq in range(a.frames):
            if cap is not None:
                ok, frame = cap.read()
                if not ok:
                    break
            else:
                frame = np.full((480, 640, 3), 90, np.uint8)
            ok, buf = cv2.imencode(".jpg", frame, [cv2.IMWRITE_JPEG_QUALITY, a.quality])
            sent = time.perf_counter()
            await ws.send(pack({"seq": seq, "ts": int((time.time() - t0) * 1000), "rotation": 0},
                               buf.tobytes()))
            msg = json.loads(await ws.recv())
            lat.append((time.perf_counter() - sent) * 1000)
            if msg.get("type") == "error":
                print("Error:", msg)
                continue
            if seq % 15 == 0:
                print(f"seq={seq} detectado={msg['detected']} reps={msg['reps']} "
                      f"fase={msg['phase']} ida_y_vuelta={lat[-1]:.0f} ms metricas={msg['metrics']}")
            if cap is not None and not a.no_window:
                cv2.imshow("Powerlifting AI - prueba", draw(frame, msg, conns))
                if cv2.waitKey(1) & 0xFF == ord("q"):
                    break
        await ws.send(json.dumps({"type": "stop"}))
        summary = json.loads(await ws.recv())
        print("Resumen:", {k: summary.get(k) for k in ("repetitions", "frames_received", "mean_inference_ms", "detection_rate")})
        if lat:
            lat.sort()
            print(f"Latencia ida y vuelta: mediana {lat[len(lat)//2]:.0f} ms, p95 {lat[int(len(lat)*0.95)-1]:.0f} ms, "
                  f"fps efectivos {len(lat)/(time.time()-t0):.1f}")
    if cap is not None:
        cap.release()
        cv2.destroyAllWindows()


def main() -> None:
    p = argparse.ArgumentParser()
    p.add_argument("--host", default="127.0.0.1")
    p.add_argument("--port", type=int, default=8000)
    p.add_argument("--token", default="")
    p.add_argument("--exercise", default="squat", choices=["squat", "bench_press", "deadlift"])
    p.add_argument("--view", choices=["lateral", "frontal"], help="vista de la cámara")
    p.add_argument("--video", help="Archivo de video en lugar de la cámara web")
    p.add_argument("--synthetic", action="store_true", help="Imágenes vacías (útil con POSE_BACKEND=fake)")
    p.add_argument("--frames", type=int, default=600)
    p.add_argument("--quality", type=int, default=70)
    p.add_argument("--no-window", action="store_true")
    asyncio.run(run(p.parse_args()))


if __name__ == "__main__":
    main()
