"""Envío de códigos de verificación por correo (SMTP con STARTTLS).

Sin ``SMTP_HOST`` configurado:
- en desarrollo y pruebas, el código se escribe en el registro del servidor
  (y en ``OUTBOX`` durante las pruebas) para poder probar sin cuenta de correo;
- en producción se lanza ``EmailNotConfigured`` y el registro se rechaza.
"""
from __future__ import annotations

import logging
import smtplib
import ssl
from email.message import EmailMessage

from app.core.config import Settings

log = logging.getLogger("app.email")

# Solo para pruebas automáticas: (destinatario, propósito, código).
OUTBOX: list[tuple[str, str, str]] = []

_SUBJECTS = {
    "email": "Código para verificar tu correo",
    "reset": "Código para restablecer tu contraseña",
}


class EmailNotConfigured(RuntimeError):
    pass


def send_code(settings: Settings, to: str, purpose: str, code: str) -> None:
    subject = f"{settings.app_name}: {_SUBJECTS[purpose]}"
    body = (
        f"Tu código es: {code}\n\n"
        f"Vence en {settings.verification_code_minutes} minutos. "
        "Si no solicitaste este código, ignora este mensaje.\n"
    )
    if not settings.smtp_host:
        if settings.environment == "production":
            raise EmailNotConfigured("El envío de correos no está configurado (SMTP_HOST)")
        if settings.environment == "test":
            OUTBOX.append((to, purpose, code))
        log.warning("SMTP sin configurar (modo %s). Código %s para %s: %s",
                    settings.environment, purpose, to, code)
        return

    msg = EmailMessage()
    msg["From"] = settings.smtp_from or settings.smtp_user
    msg["To"] = to
    msg["Subject"] = subject
    msg.set_content(body)
    with smtplib.SMTP(settings.smtp_host, settings.smtp_port, timeout=20) as smtp:
        smtp.starttls(context=ssl.create_default_context())
        if settings.smtp_user:
            smtp.login(settings.smtp_user, settings.smtp_password)
        smtp.send_message(msg)
