"""Contrato común de los motores de estimación de pose."""
from __future__ import annotations

from abc import ABC, abstractmethod
from dataclasses import dataclass, field

import numpy as np


@dataclass(frozen=True)
class Landmark:
    """Punto clave en coordenadas normalizadas [0, 1] de la imagen ya rotada.

    ``confidence`` es la visibilidad/confianza que reporta el modelo; no es
    una medida del error de localización.
    """

    x: float
    y: float
    confidence: float
    z: float | None = None


@dataclass
class PoseResult:
    detected: bool
    image_width: int
    image_height: int
    landmarks: dict[str, Landmark] = field(default_factory=dict)
    inference_ms: float = 0.0

    def to_pixels(self) -> dict[str, tuple[float, float, float]]:
        """Coordenadas en píxeles (necesarias para calcular ángulos sin
        distorsión por la relación de aspecto de la imagen)."""
        w, h = self.image_width, self.image_height
        return {n: (lm.x * w, lm.y * h, lm.confidence) for n, lm in self.landmarks.items()}


@dataclass(frozen=True)
class ModelInfo:
    backend: str
    name: str
    version: str
    num_keypoints: int
    device: str
    license: str


class PoseEstimator(ABC):
    """Interfaz que implementa cada motor (MediaPipe, YOLO, simulado...).

    Cada conexión de video crea su propia instancia, porque los modelos en
    modo video mantienen estado de seguimiento entre fotogramas.
    """

    info: ModelInfo

    @abstractmethod
    def estimate(self, rgb_image: np.ndarray, timestamp_ms: int) -> PoseResult:
        """Recibe una imagen RGB (H, W, 3) uint8 y su marca de tiempo."""

    def close(self) -> None:  # pragma: no cover - opcional
        """Libera recursos del modelo."""
