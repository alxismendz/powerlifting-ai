"""Utilidades de red: direcciones IP locales para mostrar al usuario."""
from __future__ import annotations

import socket


def local_ipv4_addresses() -> list[str]:
    """Devuelve las IPv4 de la laptop en la red local (sin 127.x)."""
    ips: set[str] = set()
    # Truco estándar: "conectar" un socket UDP no envía datos, pero revela
    # la interfaz que usaría el sistema para salir a la red.
    try:
        with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as s:
            s.connect(("10.255.255.255", 1))
            ips.add(s.getsockname()[0])
    except OSError:
        pass
    try:
        for info in socket.getaddrinfo(socket.gethostname(), None, socket.AF_INET):
            ips.add(info[4][0])
    except OSError:
        pass
    return sorted(ip for ip in ips if not ip.startswith("127."))
