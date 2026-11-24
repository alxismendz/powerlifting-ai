"""Autenticación mínima por token.

Etapa local: si ``API_TOKEN`` está vacío, no se exige autenticación.
Etapa comercial: este módulo es el punto único que debe reemplazarse por
JWT/OAuth2 (usuarios, roles, expiración) sin tocar los endpoints.
"""
from __future__ import annotations

import hmac

from fastapi import Header, HTTPException, status

from app.core.config import get_settings


def token_is_valid(token: str | None) -> bool:
    expected = get_settings().api_token
    if not expected:
        return True
    return token is not None and hmac.compare_digest(token, expected)


async def require_api_key(x_api_key: str | None = Header(default=None)) -> None:
    if not token_is_valid(x_api_key):
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Token inválido")
