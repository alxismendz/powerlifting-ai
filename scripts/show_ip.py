"""Muestra las IP locales de la laptop para escribirlas en la app móvil."""
import socket

ips = set()
try:
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as s:
        s.connect(("10.255.255.255", 1))
        ips.add(s.getsockname()[0])
except OSError:
    pass
for info in socket.getaddrinfo(socket.gethostname(), None, socket.AF_INET):
    ips.add(info[4][0])
print("Direcciones de esta laptop en la red local:")
for ip in sorted(i for i in ips if not i.startswith("127.")):
    print(f"   http://{ip}:8000   (use {ip} en la app)")
print("Si hay varias, use la de la interfaz Wi-Fi (verifique con: ipconfig).")
