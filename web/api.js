// Acceso a la API del servidor (mismos endpoints que la app Android).
// Los tokens se guardan en este navegador; el de acceso dura 60 min y se
// renueva solo con el de renovación (30 días).

const CLAVE = 'powerlifting-ai.tokens';

export class ErrorApi extends Error {
  constructor(estado, mensaje) {
    super(mensaje);
    this.estado = estado;
  }
}

export class SesionVencida extends ErrorApi {
  constructor() {
    super(401, 'Tu sesión venció. Inicia sesión de nuevo.');
  }
}

export function hayCuenta() {
  return leerTokens() !== null;
}

function leerTokens() {
  try {
    const t = JSON.parse(localStorage.getItem(CLAVE));
    return t && t.access_token && t.refresh_token ? t : null;
  } catch {
    return null;
  }
}

export function guardarTokens(t) {
  // Se renueva un minuto antes de que venza.
  const vence = Date.now() + Math.max(60, (t.expires_in || 3600) - 60) * 1000;
  localStorage.setItem(CLAVE, JSON.stringify({
    access_token: t.access_token, refresh_token: t.refresh_token, vence,
  }));
}

export function borrarTokens() {
  localStorage.removeItem(CLAVE);
}

let renovando = null;

async function renovar() {
  if (!renovando) {
    renovando = (async () => {
      const t = leerTokens();
      if (!t) throw new SesionVencida();
      const r = await fetch('/api/v1/auth/refresh', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ refresh_token: t.refresh_token }),
      });
      if (r.status === 401) {
        borrarTokens();
        throw new SesionVencida();
      }
      if (!r.ok) throw new ErrorApi(r.status, 'No se pudo renovar la sesión. Revisa la conexión.');
      const nuevos = await r.json();
      guardarTokens(nuevos);
      return nuevos.access_token;
    })().finally(() => { renovando = null; });
  }
  return renovando;
}

/** Token de acceso vigente (lo renueva si está por vencer). */
export async function tokenVigente({ forzar = false } = {}) {
  const t = leerTokens();
  if (!t) throw new SesionVencida();
  if (forzar || Date.now() >= t.vence) return renovar();
  return t.access_token;
}

function mensajeDeError(cuerpo, estado) {
  const d = cuerpo && cuerpo.detail;
  if (typeof d === 'string') return d;
  if (Array.isArray(d)) {
    // Errores de validación de FastAPI/pydantic.
    return d.map((e) => String(e.msg || '').replace(/^Value error, /, '')).filter(Boolean).join('. ')
      || 'Datos no válidos';
  }
  if (estado === 0) return 'Sin conexión con el servidor.';
  return `Error del servidor (${estado})`;
}

/**
 * Llama a la API. `auth`: añade el token y reintenta una vez si venció.
 */
export async function api(ruta, { metodo = 'GET', cuerpo, auth = true } = {}) {
  for (let intento = 0; intento < 2; intento += 1) {
    const headers = {};
    if (cuerpo !== undefined) headers['Content-Type'] = 'application/json';
    if (auth) headers.Authorization = `Bearer ${await tokenVigente({ forzar: intento > 0 })}`;
    let r;
    try {
      r = await fetch(ruta, {
        method: metodo, headers, body: cuerpo === undefined ? undefined : JSON.stringify(cuerpo),
      });
    } catch {
      throw new ErrorApi(0, 'Sin conexión con el servidor. Revisa tu internet.');
    }
    if (r.status === 401 && auth && intento === 0) continue;
    let datos = null;
    try {
      datos = await r.json();
    } catch {
      datos = null;
    }
    if (!r.ok) {
      if (r.status === 401 && auth) {
        borrarTokens();
        throw new SesionVencida();
      }
      throw new ErrorApi(r.status, mensajeDeError(datos, r.status));
    }
    return datos;
  }
  throw new SesionVencida();
}

export async function cerrarSesion() {
  try {
    await api('/api/v1/auth/logout', { metodo: 'POST' });
  } catch {
    // Aunque falle, se borra la sesión de este navegador.
  }
  borrarTokens();
}
