"""Informe de progreso: indicadores por sesión, mínimos de datos, tendencia y acceso."""
from __future__ import annotations

from datetime import datetime, timedelta, timezone

import pytest

from core.progreso import (
    MIN_SESIONES_TENDENCIA,
    UmbralVigente,
    analizar_progreso,
    tendencia,
    umbrales_vigentes,
)

T0 = datetime(2026, 12, 1, 10, 0, tzinfo=timezone.utc)


def _regla(rid: str, estado: str, valor: float | None, umbral: float | None = 50.0) -> dict:
    return {"rule_id": rid, "status": estado, "value": valor, "threshold": umbral, "comparator": "<=",
            "feature": "f", "description": rid, "kind": "biomecanico", "threshold_status": "borrador"}


def _sesion(i: int, dia: float, fallas: int, reps: int = 5, ej: str = "squat") -> dict:
    repeticiones = []
    for k in range(reps):
        valor = 60.0 if k < fallas else 40.0
        estado = "no_cumple" if k < fallas else "cumple"
        repeticiones.append({"rules": [_regla("tronco", estado, valor),
                                       _regla("profundidad", "no_configurado", -0.1, None)]})
    return {"id": f"s{i}", "exercise": ej, "started_at": T0 + timedelta(days=dia), "repetitions": repeticiones}


def test_indicadores_por_sesion():
    inf = analizar_progreso([_sesion(0, 0, fallas=2)])
    sq = inf["ejercicios"]["squat"]
    f = sq["sesiones"][0]
    assert (f["repeticiones"], f["evaluadas"], f["sin_fallas"]) == (5, 5, 3)
    assert f["tasa_sin_fallas"] == pytest.approx(0.6)
    assert f["reglas"]["tronco"]["tasa_falla"] == pytest.approx(0.4)
    assert f["reglas"]["tronco"]["valor_medio"] == pytest.approx(48.0)
    # Medida de solo referencia: valor sin veredicto ni tasa de falla.
    assert sq["reglas"]["profundidad"]["solo_referencia"]
    assert f["reglas"]["profundidad"]["tasa_falla"] is None
    assert "tasa_falla" not in sq["tendencia"]["reglas"]["profundidad"]


def test_sin_datos_suficientes_no_hay_tendencia_ni_proyeccion():
    pocas = [_sesion(i, i * 3, fallas=4 - i) for i in range(MIN_SESIONES_TENDENCIA - 1)]
    t = analizar_progreso(pocas)["ejercicios"]["squat"]["tendencia"]["tasa_sin_fallas"]
    assert not t["disponible"] and t["interpretacion"] == "datos_insuficientes"
    # Sesiones con menos de 3 repeticiones evaluadas no cuentan.
    cortas = [_sesion(i, i * 3, fallas=0, reps=2) for i in range(8)]
    sq = analizar_progreso(cortas)["ejercicios"]["squat"]
    assert sq["totales"]["sesiones_validas"] == 0 and not sq["tendencia"]["tasa_sin_fallas"]["disponible"]
    # Mismo día: hay sesiones suficientes pero no periodo.
    mismo_dia = [_sesion(i, i * 0.01, fallas=i % 3) for i in range(6)]
    t = analizar_progreso(mismo_dia)["ejercicios"]["squat"]["tendencia"]["tasa_sin_fallas"]
    assert not t["disponible"] and "menos de un día" in t["motivo"]


def test_tendencia_sin_proyeccion_si_el_periodo_es_corto():
    ses = [_sesion(i, i * 1.0, fallas=max(0, 4 - i)) for i in range(5)]  # 4 días
    t = analizar_progreso(ses)["ejercicios"]["squat"]["tendencia"]["tasa_sin_fallas"]
    assert t["disponible"] and not t["proyeccion"]["disponible"]


def test_mejora_clara_se_detecta_y_proyecta_con_limites():
    fallas = [8, 8, 7, 7, 6, 6, 5, 5]
    ses = [_sesion(i, i * 3.0, fallas=f, reps=10) for i, f in enumerate(fallas)]  # 21 días
    sq = analizar_progreso(ses)["ejercicios"]["squat"]
    t = sq["tendencia"]["tasa_sin_fallas"]
    assert t["interpretacion"] == "mejora" and t["ic95_por_semana"][0] > 0
    p = t["proyeccion"]
    assert p["disponible"] and p["horizonte_dias"] == pytest.approx(21.0)
    assert 0.0 <= p["ip95"][0] <= p["valor"] <= p["ip95"][1] <= 1.0
    assert p["fecha"] == (T0 + timedelta(days=42)).date().isoformat()
    tf = sq["tendencia"]["reglas"]["tronco"]["tasa_falla"]
    assert tf["interpretacion"] == "mejora" and tf["direccion"] == "baja"
    m = sq["mitades"]
    assert m["disponible"] and m["primera"]["tasa_sin_fallas"] < m["segunda"]["tasa_sin_fallas"]


def test_no_proyecta_si_la_recta_sale_de_0_a_100():
    fallas = [5, 4, 4, 3, 2, 2, 1, 0]  # llegaría a más de 100 % sin fallas
    ses = [_sesion(i, i * 3.0, fallas=f) for i, f in enumerate(fallas)]
    t = analizar_progreso(ses)["ejercicios"]["squat"]["tendencia"]["tasa_sin_fallas"]
    assert t["interpretacion"] == "mejora"
    assert not t["proyeccion"]["disponible"] and "rango" in t["proyeccion"]["motivo"]


def test_datos_ruidosos_sin_tendencia_clara():
    fallas = [1, 4, 0, 5, 2, 3, 1, 4]
    ses = [_sesion(i, i * 2.0, fallas=f) for i, f in enumerate(fallas)]
    t = analizar_progreso(ses)["ejercicios"]["squat"]["tendencia"]["tasa_sin_fallas"]
    assert t["interpretacion"] == "sin_tendencia_clara"


def test_recta_exacta():
    t = tendencia([0, 7, 14, 21, 28], [10, 9, 8, 7, 6])
    assert t["pendiente_por_semana"] == pytest.approx(-1.0)
    assert t["proyeccion"]["valor"] == pytest.approx(2.0)  # 28 días después de la última


def test_reevalua_con_el_umbral_vigente():
    # Guardado con umbral 50 (60 → no cumple); hoy el umbral es 65 → cumple.
    vigentes = {"tronco": UmbralVigente(65.0, "<=", "borrador", "Tronco", "biomecanico")}
    sq = analizar_progreso([_sesion(0, 0, fallas=2)], vigentes)["ejercicios"]["squat"]
    assert sq["sesiones"][0]["sin_fallas"] == 5
    assert sq["totales"]["veredictos_reevaluados"] == 2
    assert sq["reglas"]["tronco"]["umbral"] == 65.0


def test_umbrales_vigentes_leen_la_configuracion():
    u = umbrales_vigentes()
    assert u["squat_depth"].threshold is None and u["squat_depth"].threshold_status == "pendiente"
    assert u["squat_no_downward_movement"].threshold is not None


def test_api_progreso_privado(monkeypatch, jpeg_bytes):
    from fastapi.testclient import TestClient

    from app.core.config import get_settings
    from app.main import app
    from tests.test_auth import ADMIN, _auth, _register_and_verify, _stream_one

    s = get_settings()
    monkeypatch.setattr(s, "auth_mode", "users")
    monkeypatch.setattr(s, "admin_emails", [ADMIN])
    with TestClient(app) as client:
        a = _register_and_verify(client, "progreso.a@example.com")
        b = _register_and_verify(client, "progreso.b@example.com")
        admin = _register_and_verify(client, ADMIN) if not _existe(client, ADMIN) else _login(client, ADMIN)
        _stream_one(client, a, jpeg_bytes)
        mio = client.get("/api/v1/progress", headers=_auth(a))
        assert mio.status_code == 200
        assert "squat" in mio.json()["ejercicios"] and mio.json()["metodo"]["estado"] == "experimental"
        uid_a = mio.json()["user_id"]
        assert client.get(f"/api/v1/progress?user_id={uid_a}", headers=_auth(b)).status_code == 403
        assert client.get("/api/v1/progress/athletes", headers=_auth(b)).status_code == 403
        lista = client.get("/api/v1/progress/athletes", headers=_auth(admin)).json()
        assert any(x["user_id"] == uid_a for x in lista)
        otro = client.get(f"/api/v1/progress?user_id={uid_a}", headers=_auth(admin)).json()
        assert otro["user_id"] == uid_a and "squat" in otro["ejercicios"]
        assert client.get("/api/v1/progress").status_code == 401


def _existe(client, email: str) -> bool:
    r = client.post("/api/v1/auth/login", json={"email": email, "password": "clave segura 2026"})
    return r.status_code == 200


def _login(client, email: str) -> dict:
    return client.post("/api/v1/auth/login", json={"email": email, "password": "clave segura 2026"}).json()
