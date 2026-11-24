"""Decodificación y preparación de los fotogramas recibidos del teléfono.

El teléfono envía el fotograma tal como lo entrega el sensor (normalmente
"acostado") comprimido en JPEG, junto con los grados que hay que girarlo en
sentido horario para que la persona quede de pie. Girarlo aquí evita gastar
batería en el teléfono y deja la imagen en la orientación que esperan los
modelos de pose.
"""
from __future__ import annotations

import cv2
import numpy as np

_ROTATIONS = {
    90: cv2.ROTATE_90_CLOCKWISE,
    180: cv2.ROTATE_180,
    270: cv2.ROTATE_90_COUNTERCLOCKWISE,
}


class FrameDecodeError(ValueError):
    pass


def decode_jpeg(data: bytes) -> np.ndarray:
    """JPEG -> imagen BGR (formato nativo de OpenCV)."""
    buf = np.frombuffer(data, dtype=np.uint8)
    img = cv2.imdecode(buf, cv2.IMREAD_COLOR)
    if img is None:
        raise FrameDecodeError("No se pudo decodificar el JPEG")
    return img


def prepare_frame(
    bgr: np.ndarray, rotation_deg: int = 0, mirror: bool = False, max_side: int = 960
) -> np.ndarray:
    """Gira, espeja (opcional) y limita el tamaño. Devuelve RGB para el modelo."""
    rot = int(rotation_deg) % 360
    if rot in _ROTATIONS:
        bgr = cv2.rotate(bgr, _ROTATIONS[rot])
    if mirror:
        bgr = cv2.flip(bgr, 1)
    h, w = bgr.shape[:2]
    scale = max_side / max(h, w)
    if scale < 1.0:
        bgr = cv2.resize(bgr, (int(w * scale), int(h * scale)), interpolation=cv2.INTER_AREA)
    return cv2.cvtColor(bgr, cv2.COLOR_BGR2RGB)
