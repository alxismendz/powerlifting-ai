// Sesión en vivo desde el navegador: cámara + WebSocket /ws/v1/stream.
//
// Mismo protocolo que la app Android (docs/03_protocolo_comunicacion.md):
// mensaje "start", fotogramas binarios [4 bytes][encabezado JSON][JPEG] y
// "stop" al final. Por internet (https) se envían imágenes ligeras (lado
// mayor 320 px, JPEG 50) con hasta 3 fotogramas en vuelo, como la app
// Android con datos móviles. El servidor y sus umbrales no cambian.

import { SesionVencida, tokenVigente } from './api.js';

export const SUBPROTOCOLO = 'powerlifting-ai.v1';
const TIEMPO_MAXIMO_RESPUESTA_MS = 2000;
const MAXIMO_REINTENTOS = 5;
const FPS_MAXIMO = 15;

export function configuracionRed() {
  const seguro = location.protocol === 'https:';
  return seguro
    ? { seguro, maximoEnVuelo: 3, ladoMayor: 320, calidad: 0.5 }
    : { seguro, maximoEnVuelo: 1, ladoMayor: 640, calidad: 0.7 };
}

export function empaquetarFotograma(encabezado, jpeg) {
  const h = new TextEncoder().encode(JSON.stringify(encabezado));
  const salida = new Uint8Array(4 + h.length + jpeg.byteLength);
  new DataView(salida.buffer).setUint32(0, h.length, false);
  salida.set(h, 4);
  salida.set(new Uint8Array(jpeg), 4 + h.length);
  return salida.buffer;
}

export class SesionEnVivo {
  constructor({ ejercicio, video, alCambiar }) {
    this.ejercicio = ejercicio;
    this.video = video;
    this.alCambiar = alCambiar || (() => {});
    this.red = configuracionRed();
    this.camara = 'back';
    this.estado = 'desconectado'; // conectando | listo | reconectando | error | desconectado
    this.mensajeError = null;
    this.info = null; // mensaje "ready"
    this.ultimo = null; // último mensaje "pose"
    this.repeticiones = [];
    this.latenciaMs = 0;
    this.fps = 0;
    this.perdidos = 0;
    this.conversionMs = 0;
    this.descartados = 0;
    this._marcas = [];
    this._pendientes = new Map();
    this._seq = 0;
    this._ws = null;
    this._stream = null;
    this._detenido = false;
    this._reintentos = 0;
    this._convirtiendo = false;
    this._ultimaCaptura = -1e9;
    this._ultimaLatencia = null;
    this._t0 = performance.now();
    this._lienzo = document.createElement('canvas');
    this._resumen = null;
    this._wakeLock = null;
  }

  async iniciar() {
    await this.abrirCamara();
    await this.conectar();
    this._bucle = setInterval(() => this._tick(), 20);
    this._vigilante = setInterval(() => this._vigilar(), 500);
    this._alVisibilidad = () => {
      if (document.visibilityState === 'visible') this._pedirPantallaEncendida();
    };
    document.addEventListener('visibilitychange', this._alVisibilidad);
    this._pedirPantallaEncendida();
  }

  async _pedirPantallaEncendida() {
    try {
      if ('wakeLock' in navigator) this._wakeLock = await navigator.wakeLock.request('screen');
    } catch {
      // No disponible (Safari antiguo o modo ahorro): no impide la sesión.
    }
  }

  async abrirCamara() {
    this._cerrarCamara();
    if (!navigator.mediaDevices || !navigator.mediaDevices.getUserMedia) {
      throw new Error(location.protocol === 'https:'
        ? 'Este navegador no permite usar la cámara.'
        : 'La cámara solo funciona con la dirección https:// del servidor.');
    }
    try {
      this._stream = await navigator.mediaDevices.getUserMedia({
        audio: false,
        video: {
          facingMode: this.camara === 'front' ? 'user' : { ideal: 'environment' },
          width: { ideal: 640 },
          height: { ideal: 480 },
        },
      });
    } catch (e) {
      if (e && e.name === 'NotAllowedError') {
        throw new Error('Permiso de cámara denegado. En iPhone: Ajustes > Safari > Cámara > Permitir, y recarga la página.');
      }
      throw new Error(`No se pudo abrir la cámara (${e && e.name ? e.name : e}).`);
    }
    this.video.srcObject = this._stream;
    this.video.setAttribute('playsinline', '');
    this.video.muted = true;
    await this.video.play().catch(() => {});
    this.alCambiar();
  }

  async cambiarCamara() {
    this.camara = this.camara === 'back' ? 'front' : 'back';
    this._generacion = (this._generacion || 0) + 1; // descarta la conversión en curso
    await this.abrirCamara();
  }

  _cerrarCamara() {
    if (this._stream) this._stream.getTracks().forEach((t) => t.stop());
    this._stream = null;
  }

  async conectar() {
    this._detenido = false;
    this._cambiarEstado(this._reintentos === 0 ? 'conectando' : 'reconectando');
    let token;
    try {
      token = await tokenVigente();
    } catch (e) {
      this.mensajeError = e instanceof SesionVencida ? e.message : 'No se pudo renovar la sesión.';
      this._detenido = true;
      this._cambiarEstado('error');
      return;
    }
    const url = `${this.red.seguro ? 'wss' : 'ws'}://${location.host}/ws/v1/stream`;
    let ws;
    try {
      ws = new WebSocket(url, [SUBPROTOCOLO, `auth.${token}`]);
    } catch (e) {
      this.mensajeError = `No se pudo conectar (${e})`;
      this._programarReconexion();
      return;
    }
    ws.binaryType = 'arraybuffer';
    this._ws = ws;
    ws.onopen = () => {
      ws.send(JSON.stringify({
        type: 'start',
        protocol: 1,
        exercise: this.ejercicio,
        camera: this.camara,
        record: false,
        client: {
          device_id: idNavegador(),
          platform: 'web',
          model: navigator.userAgent.slice(0, 120),
          app_version: 'web-0.3.0',
        },
      }));
    };
    ws.onmessage = (ev) => this._alRecibir(ev.data);
    ws.onclose = (ev) => this._alCerrarse(ws, ev);
    ws.onerror = () => {};
  }

  _tick() {
    if (this.estado !== 'listo' || this._convirtiendo || document.visibilityState !== 'visible') return;
    if (this._pendientes.size >= this.red.maximoEnVuelo) return;
    const v = this.video;
    if (!v.videoWidth || !v.videoHeight || v.readyState < 2) return;
    const ahora = performance.now();
    if (ahora - this._ultimaCaptura < 1000 / FPS_MAXIMO) return;
    this._ultimaCaptura = ahora;
    this._convirtiendo = true;
    const escala = Math.min(1, this.red.ladoMayor / Math.max(v.videoWidth, v.videoHeight));
    const w = Math.round(v.videoWidth * escala);
    const h = Math.round(v.videoHeight * escala);
    const c = this._lienzo;
    if (c.width !== w) c.width = w;
    if (c.height !== h) c.height = h;
    c.getContext('2d').drawImage(v, 0, 0, w, h);
    const ts = Math.round(ahora - this._t0);
    const generacion = this._generacion || 0;
    c.toBlob(async (blob) => {
      try {
        if (!blob || generacion !== (this._generacion || 0)) {
          this.descartados += 1;
          return;
        }
        const jpeg = await blob.arrayBuffer();
        const conv = performance.now() - ahora;
        this.conversionMs = this.conversionMs ? this.conversionMs * 0.8 + conv * 0.2 : conv;
        this._enviar(jpeg, ts, conv);
      } finally {
        this._convirtiendo = false;
      }
    }, 'image/jpeg', this.red.calidad);
  }

  _enviar(jpeg, ts, conv) {
    const ws = this._ws;
    if (!ws || ws.readyState !== WebSocket.OPEN || this.estado !== 'listo') return;
    if (this._pendientes.size >= this.red.maximoEnVuelo) {
      this.descartados += 1;
      return;
    }
    const seq = this._seq;
    this._seq += 1;
    const encabezado = { seq, ts, rotation: 0, conv_ms: Math.round(conv * 10) / 10,
      lost: this.perdidos, stale: this.descartados };
    if (this._ultimaLatencia !== null) encabezado.rtt_ms = Math.round(this._ultimaLatencia * 10) / 10;
    ws.send(empaquetarFotograma(encabezado, jpeg));
    this._pendientes.set(seq, performance.now());
  }

  _alRecibir(datos) {
    if (typeof datos !== 'string') return;
    let m;
    try {
      m = JSON.parse(datos);
    } catch {
      return;
    }
    switch (m.type) {
      case 'ready':
        this.info = m;
        this._reintentos = 0;
        this.mensajeError = null;
        this._pendientes.clear();
        this._cambiarEstado('listo');
        break;
      case 'pose': {
        const enviado = this._pendientes.get(m.seq);
        this._pendientes.delete(m.seq);
        // Aunque el fotograma se haya dado por perdido, el servidor ya lo
        // procesó: una repetición completada en él no se pierde.
        if (m.completed_rep) this.repeticiones.push(m.completed_rep);
        if (enviado === undefined) break;
        this.ultimo = m;
        this._registrarRespuesta(enviado);
        this.alCambiar();
        break;
      }
      case 'skip': {
        const enviado = this._pendientes.get(m.seq);
        this._pendientes.delete(m.seq);
        if (enviado !== undefined) this._registrarRespuesta(enviado);
        break;
      }
      case 'summary':
        this._resumen = m;
        if (this._alResumen) this._alResumen(m);
        break;
      case 'error':
        this.mensajeError = String(m.message || 'Error del servidor');
        this._pendientes.clear();
        if (['model_missing', 'model_error', 'bad_start', 'busy'].includes(m.code)) {
          if (m.code === 'busy') {
            this.mensajeError = 'El servidor está ocupado con otras sesiones. Intenta en un momento.';
          }
          this._detenido = true;
          this._cambiarEstado('error');
        } else {
          this.alCambiar();
        }
        break;
      default:
        break;
    }
  }

  _registrarRespuesta(enviado) {
    const ahora = performance.now();
    const ms = ahora - enviado;
    this._ultimaLatencia = ms;
    this.latenciaMs = this.latenciaMs ? this.latenciaMs * 0.8 + ms * 0.2 : ms;
    this._marcas.push(ahora);
    this._marcas = this._marcas.filter((t) => ahora - t <= 2000);
    this.fps = this._marcas.length / 2;
  }

  _vigilar() {
    const ahora = performance.now();
    let vencidos = 0;
    for (const [seq, t] of this._pendientes) {
      if (ahora - t > TIEMPO_MAXIMO_RESPUESTA_MS) {
        this._pendientes.delete(seq);
        vencidos += 1;
      }
    }
    if (ahora - (this._marcas[this._marcas.length - 1] || 0) > 2000 && this.fps) {
      this.fps = 0;
      this.alCambiar();
    }
    if (vencidos) {
      this.perdidos += vencidos;
      this.alCambiar();
    }
  }

  _alCerrarse(ws, ev) {
    if (ws !== this._ws) return;
    this._ws = null;
    this._pendientes.clear();
    if (this._alResumen) this._alResumen(null);
    if (this._detenido) {
      if (this.estado !== 'error') this._cambiarEstado('desconectado');
      return;
    }
    if (ev && ev.code === 4401) {
      // Token rechazado: se renueva una vez antes de reintentar.
      tokenVigente({ forzar: true }).then(() => this._programarReconexion(), () => {
        this.mensajeError = 'Tu sesión venció. Inicia sesión de nuevo.';
        this._detenido = true;
        this._cambiarEstado('error');
      });
      return;
    }
    this.mensajeError = this.mensajeError || 'Se perdió la conexión con el servidor';
    this._programarReconexion();
  }

  _programarReconexion() {
    if (this._detenido || this._reintentos >= MAXIMO_REINTENTOS) {
      this._cambiarEstado('error');
      return;
    }
    const espera = 1000 * (2 ** this._reintentos);
    this._reintentos += 1;
    this._cambiarEstado('reconectando');
    setTimeout(() => {
      if (!this._detenido) this.conectar();
    }, espera);
  }

  /** Finaliza la sesión y devuelve el resumen del servidor (o null). */
  async detener() {
    this._detenido = true;
    clearInterval(this._bucle);
    clearInterval(this._vigilante);
    const ws = this._ws;
    let resumen = null;
    if (ws && ws.readyState === WebSocket.OPEN && this.estado === 'listo') {
      resumen = await new Promise((resolver) => {
        const t = setTimeout(() => resolver(null), 6000);
        this._alResumen = (m) => {
          clearTimeout(t);
          resolver(m);
        };
        ws.send(JSON.stringify({ type: 'stop' }));
      });
    }
    this.liberar();
    return resumen;
  }

  liberar() {
    this._detenido = true;
    clearInterval(this._bucle);
    clearInterval(this._vigilante);
    document.removeEventListener('visibilitychange', this._alVisibilidad);
    if (this._wakeLock) this._wakeLock.release().catch(() => {});
    this._wakeLock = null;
    const ws = this._ws;
    this._ws = null;
    if (ws) {
      try {
        ws.close();
      } catch {
        // ya cerrado
      }
    }
    this._cerrarCamara();
    if (this.estado !== 'error') this.estado = 'desconectado';
  }

  _cambiarEstado(e) {
    this.estado = e;
    this.alCambiar();
  }
}

/** Identificador anónimo de este navegador (como el id de dispositivo en Android). */
function idNavegador() {
  const clave = 'powerlifting-ai.dispositivo';
  let id = localStorage.getItem(clave);
  if (!id) {
    const b = crypto.getRandomValues(new Uint8Array(8));
    id = `web-${Array.from(b, (x) => x.toString(16).padStart(2, '0')).join('')}`;
    localStorage.setItem(clave, id);
  }
  return id;
}
