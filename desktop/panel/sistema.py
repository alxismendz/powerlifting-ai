"""Estado del servidor y recursos de la laptop (Windows), sin dependencias externas.

* CPU y memoria del sistema: ``GetSystemTimes`` y ``GlobalMemoryStatusEx``.
* CPU y memoria del proceso del servidor: ``GetProcessTimes`` y
  ``GetProcessMemoryInfo`` sobre el PID que escucha en el puerto.
* Conexiones: ``netstat -ano`` (proceso que escucha y conexiones establecidas).
* Batería: ``GetSystemPowerStatus``; plan de energía: ``powercfg``.
"""
from __future__ import annotations

import ctypes
import json
import os
import subprocess
import sys
import time
import urllib.request
from ctypes import wintypes
from dataclasses import dataclass

ES_WINDOWS = sys.platform == "win32"
_SIN_VENTANA = 0x08000000 if ES_WINDOWS else 0  # CREATE_NO_WINDOW


def consultar_json(url: str, timeout: float = 2.0) -> dict | None:
    try:
        with urllib.request.urlopen(url, timeout=timeout) as r:  # noqa: S310 (servidor local)
            return json.loads(r.read().decode("utf-8"))
    except Exception:  # noqa: BLE001
        return None


def conexiones(puerto: int) -> tuple[int | None, list[str]]:
    """(PID que escucha en ``puerto``, IP remotas con conexión establecida)."""
    try:
        salida = subprocess.run(["netstat", "-ano", "-p", "TCP"], capture_output=True, text=True,
                                timeout=5, creationflags=_SIN_VENTANA).stdout
    except Exception:  # noqa: BLE001
        return None, []
    pid, remotas = None, []
    for linea in salida.splitlines():
        p = linea.split()
        if len(p) < 5 or not p[1].endswith(f":{puerto}"):
            continue
        if p[3].upper() in ("LISTENING", "ESCUCHANDO"):
            pid = int(p[4])
        elif p[3].upper() in ("ESTABLISHED", "ESTABLECIDO"):
            ip = p[2].rsplit(":", 1)[0]
            if ip not in ("127.0.0.1", "[::1]"):
                remotas.append(ip)
    return pid, sorted(set(remotas))


def plan_energia() -> str:
    try:
        s = subprocess.run(["powercfg", "/getactivescheme"], capture_output=True, text=True,
                           timeout=5, creationflags=_SIN_VENTANA).stdout
        return s.split("(", 1)[1].split(")", 1)[0] if "(" in s else s.strip()
    except Exception:  # noqa: BLE001
        return "—"


if ES_WINDOWS:
    class _FILETIME(ctypes.Structure):
        _fields_ = [("lo", wintypes.DWORD), ("hi", wintypes.DWORD)]

    class _MEMSTATUS(ctypes.Structure):
        _fields_ = [("dwLength", wintypes.DWORD), ("dwMemoryLoad", wintypes.DWORD),
                    ("ullTotalPhys", ctypes.c_uint64), ("ullAvailPhys", ctypes.c_uint64),
                    ("ullTotalPageFile", ctypes.c_uint64), ("ullAvailPageFile", ctypes.c_uint64),
                    ("ullTotalVirtual", ctypes.c_uint64), ("ullAvailVirtual", ctypes.c_uint64),
                    ("ullAvailExtendedVirtual", ctypes.c_uint64)]

    class _MEMCOUNTERS(ctypes.Structure):
        _fields_ = [("cb", wintypes.DWORD), ("PageFaultCount", wintypes.DWORD),
                    ("PeakWorkingSetSize", ctypes.c_size_t), ("WorkingSetSize", ctypes.c_size_t),
                    ("QuotaPeakPagedPoolUsage", ctypes.c_size_t), ("QuotaPagedPoolUsage", ctypes.c_size_t),
                    ("QuotaPeakNonPagedPoolUsage", ctypes.c_size_t), ("QuotaNonPagedPoolUsage", ctypes.c_size_t),
                    ("PagefileUsage", ctypes.c_size_t), ("PeakPagefileUsage", ctypes.c_size_t)]

    class _POWER(ctypes.Structure):
        _fields_ = [("ACLineStatus", ctypes.c_ubyte), ("BatteryFlag", ctypes.c_ubyte),
                    ("BatteryLifePercent", ctypes.c_ubyte), ("SystemStatusFlag", ctypes.c_ubyte),
                    ("BatteryLifeTime", wintypes.DWORD), ("BatteryFullLifeTime", wintypes.DWORD)]

    _k32 = ctypes.WinDLL("kernel32", use_last_error=True)
    _psapi = ctypes.WinDLL("psapi", use_last_error=True)

    def _ft(f: _FILETIME) -> int:
        return (f.hi << 32) | f.lo


@dataclass
class Muestra:
    cpu_sistema: float | None = None   # %
    ram_sistema: float | None = None   # %
    ram_total_gb: float | None = None
    cpu_servidor: float | None = None  # % de toda la CPU
    ram_servidor_mb: float | None = None
    bateria: int | None = None         # %
    conectada: bool | None = None


class MonitorRecursos:
    """Calcula porcentajes de CPU entre dos lecturas consecutivas."""

    def __init__(self) -> None:
        self._prev_sis: tuple[int, int] | None = None
        self._prev_proc: tuple[int, int, float] | None = None
        self.nucleos = os.cpu_count() or 1

    def leer(self, pid: int | None) -> Muestra:
        m = Muestra()
        if not ES_WINDOWS:
            return m
        idle, kern, user = _FILETIME(), _FILETIME(), _FILETIME()
        if _k32.GetSystemTimes(ctypes.byref(idle), ctypes.byref(kern), ctypes.byref(user)):
            total, libre = _ft(kern) + _ft(user), _ft(idle)  # kernel incluye el tiempo libre
            if self._prev_sis:
                dt, di = total - self._prev_sis[0], libre - self._prev_sis[1]
                m.cpu_sistema = max(0.0, min(100.0, 100.0 * (dt - di) / dt)) if dt else None
            self._prev_sis = (total, libre)
        ms = _MEMSTATUS()
        ms.dwLength = ctypes.sizeof(_MEMSTATUS)
        if _k32.GlobalMemoryStatusEx(ctypes.byref(ms)):
            m.ram_sistema = float(ms.dwMemoryLoad)
            m.ram_total_gb = ms.ullTotalPhys / 2**30
        ps = _POWER()
        if _k32.GetSystemPowerStatus(ctypes.byref(ps)):
            m.bateria = None if ps.BatteryLifePercent == 255 else int(ps.BatteryLifePercent)
            m.conectada = {0: False, 1: True}.get(ps.ACLineStatus)
        if pid:
            h = _k32.OpenProcess(0x1000 | 0x0010, False, pid)  # QUERY_LIMITED_INFORMATION | VM_READ
            if h:
                try:
                    c, e, k, u = _FILETIME(), _FILETIME(), _FILETIME(), _FILETIME()
                    if _k32.GetProcessTimes(h, ctypes.byref(c), ctypes.byref(e), ctypes.byref(k), ctypes.byref(u)):
                        cpu, ahora = _ft(k) + _ft(u), time.perf_counter()
                        if self._prev_proc and self._prev_proc[0] == pid:
                            dt = ahora - self._prev_proc[2]
                            if dt > 0:
                                m.cpu_servidor = 100.0 * (cpu - self._prev_proc[1]) / 1e7 / dt / self.nucleos
                        self._prev_proc = (pid, cpu, ahora)
                    mc = _MEMCOUNTERS()
                    mc.cb = ctypes.sizeof(_MEMCOUNTERS)
                    if _psapi.GetProcessMemoryInfo(h, ctypes.byref(mc), mc.cb):
                        m.ram_servidor_mb = mc.WorkingSetSize / 2**20
                finally:
                    _k32.CloseHandle(h)
        return m
