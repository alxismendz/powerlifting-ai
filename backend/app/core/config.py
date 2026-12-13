"""Configuración central del backend.

Todos los valores se leen de variables de entorno o del archivo ``.env`` en la
raíz del proyecto (ver ``.env.example``). Así, el mismo código funciona en la
laptop, en un contenedor Docker o en un servidor GPU en la nube cambiando solo
la configuración, sin modificar el código.
"""
from __future__ import annotations

from functools import lru_cache
from pathlib import Path
from typing import Literal

from pydantic import Field
from pydantic_settings import BaseSettings, SettingsConfigDict

from core.pipeline import SignalConfig
from core.pose.factory import PoseConfig

# backend/app/core/config.py -> raíz del proyecto (Powerlifting_AI/)
PROJECT_ROOT = Path(__file__).resolve().parents[3]


class Settings(BaseSettings):
    model_config = SettingsConfigDict(
        env_file=(PROJECT_ROOT / ".env", ".env"),
        env_file_encoding="utf-8",
        extra="ignore",
    )

    # --- Aplicación -------------------------------------------------------
    app_name: str = "Powerlifting AI"
    app_version: str = "0.2.0"
    environment: Literal["development", "production", "test"] = "development"
    log_level: str = "INFO"
    log_dir: Path = PROJECT_ROOT / "logs"

    # --- Red ----------------------------------------------------------------
    host: str = "0.0.0.0"  # 0.0.0.0 = acepta conexiones de la red local (Wi-Fi)
    port: int = 8000
    cors_origins: list[str] = Field(default_factory=lambda: ["*"])
    # Aplicación web en /web/ (para iPhone u otros navegadores, sin instalar).
    web_enabled: bool = True

    # Descubrimiento automático en la red local (UDP broadcast).
    discovery_enabled: bool = True
    discovery_port: int = 37020

    # --- Seguridad ------------------------------------------------------------
    # Vacío = sin autenticación (solo para la red local de desarrollo).
    # En producción se debe definir un token y usar TLS (wss://, https://).
    api_token: str = ""
    # "off": comportamiento anterior (solo API_TOKEN opcional, un usuario local).
    # "users": cada deportista inicia sesión; obligatorio antes de exponer el
    # servidor a internet (Tailscale Funnel).
    auth_mode: Literal["off", "users"] = "off"
    # Correos que reciben el rol de administrador (acceso a todos los deportistas).
    admin_emails: list[str] = Field(default_factory=list)
    access_token_minutes: int = 60
    refresh_token_days: int = 30
    verification_code_minutes: int = 15
    verification_max_attempts: int = 5
    max_failed_logins: int = 5
    lockout_minutes: int = 15
    consent_version: str = "v1-2026-12"
    # Envío de códigos por correo (SMTP). Vacío: en desarrollo el código se
    # escribe en el registro del servidor; en producción se rechaza el registro.
    smtp_host: str = ""
    smtp_port: int = 587
    smtp_user: str = ""
    smtp_password: str = ""
    smtp_from: str = ""

    # --- Motor de estimación de pose -------------------------------------------
    pose_backend: Literal["mediapipe", "yolo", "fake"] = "mediapipe"
    models_dir: Path = PROJECT_ROOT / "models"
    mediapipe_model: str = "pose/pose_landmarker_full.task"
    yolo_model: str = "pose/yolo11n-pose.pt"
    yolo_device: str = "cuda:0"  # "cpu" si no hay GPU NVIDIA disponible
    min_detection_confidence: float = 0.5
    min_tracking_confidence: float = 0.5

    # Procesamiento de puntos clave
    keypoint_min_confidence: float = 0.5
    keypoint_max_hold_frames: int = 3
    one_euro_min_cutoff: float = 1.0
    one_euro_beta: float = 0.05

    # Límite de entrada: los fotogramas más grandes se reducen antes de inferir.
    max_input_side: int = 960
    max_concurrent_streams: int = 2

    # --- Persistencia -----------------------------------------------------------
    database_url: str = f"sqlite:///{(PROJECT_ROOT / 'data' / 'powerlifting.db').as_posix()}"
    storage_root: Path = PROJECT_ROOT / "datasets"
    # Grabación para construir datasets propios (requiere consentimiento).
    record_landmarks: bool = False
    record_frames: bool = False

    @property
    def mediapipe_model_path(self) -> Path:
        return self.models_dir / self.mediapipe_model

    @property
    def yolo_model_path(self) -> Path:
        return self.models_dir / self.yolo_model

    def signal_config(self) -> SignalConfig:
        return SignalConfig(
            keypoint_min_confidence=self.keypoint_min_confidence,
            keypoint_max_hold_frames=self.keypoint_max_hold_frames,
            one_euro_min_cutoff=self.one_euro_min_cutoff,
            one_euro_beta=self.one_euro_beta,
        )

    def pose_config(self) -> PoseConfig:
        """Traduce la configuración de la aplicación al contrato del núcleo."""
        return PoseConfig(
            backend=self.pose_backend,
            mediapipe_model_path=self.mediapipe_model_path,
            yolo_model_path=self.yolo_model_path,
            yolo_device=self.yolo_device,
            min_detection_confidence=self.min_detection_confidence,
            min_tracking_confidence=self.min_tracking_confidence,
        )


@lru_cache
def get_settings() -> Settings:
    return Settings()
