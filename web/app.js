// Powerlifting AI en el navegador (iPhone, Android o computadora).
// Cliente del mismo servidor que la app Android: misma cuenta, mismas
// sesiones, mismo análisis. Sin instalar nada.

import {
  api, borrarTokens, cerrarSesion, ErrorApi, guardarTokens, hayCuenta, SesionVencida,
} from './api.js';
import { graficaLineas } from './graficas.js';
import { datosHistoria, dibujarHistoria, partesDisponibles } from './historia.js';
import { configuracionRed, SesionEnVivo } from './sesion.js';
import {
  CARACTERISTICAS, EJERCICIOS, ESTADOS_REGLA, ESTADOS_REPETICION, FASES, fecha, formatear,
  INTERPRETACION, METRICAS, porcentaje, textoEspera,
} from './textos.js';

const raiz = document.getElementById('app');
let sesionActiva = null;
let cuenta = null; // GET /auth/me
let ultimoResultado = null; // { ejercicio, resumen }
let correoPendiente = '';
let ultimoInforme = null; // último /progress mostrado (para la historia)

// --- Utilidades de DOM (sin innerHTML: los datos se escriben como texto) ----

function h(tag, attrs, ...hijos) {
  const e = document.createElement(tag);
  for (const [k, v] of Object.entries(attrs || {})) {
    if (v === null || v === undefined || v === false) continue;
    if (k.startsWith('on')) e.addEventListener(k.slice(2), v);
    else if (k === 'class') e.className = v;
    else if (k === 'value') e.value = v;
    else e.setAttribute(k, v === true ? '' : v);
  }
  agregar(e, hijos);
  return e;
}

function agregar(e, hijos) {
  for (const c of hijos.flat(Infinity)) {
    if (c === null || c === undefined || c === false) continue;
    e.append(c instanceof Node ? c : document.createTextNode(String(c)));
  }
}

/** Como replaceChildren, pero ignora null/false (replaceChildren los escribiría como texto). */
function poner(e, ...hijos) {
  e.replaceChildren();
  agregar(e, hijos);
}

function mostrar(...nodos) {
  poner(raiz, ...nodos);
  window.scrollTo(0, 0);
}

function ir(ruta) {
  if (location.hash === ruta) enrutar();
  else location.hash = ruta;
}

function encabezado(titulo, { volver = '#/inicio', acciones = [] } = {}) {
  return h('header', { class: 'barra' },
    volver ? h('a', { class: 'volver', href: volver, 'aria-label': 'Volver' }, '‹') : h('span', { class: 'logo-mini' }),
    h('h1', {}, titulo),
    h('div', { class: 'acciones' }, acciones));
}

function aviso(texto, tipo = 'aviso') {
  return h('p', { class: `nota ${tipo}` }, texto);
}

function cargando(texto = 'Cargando...') {
  return h('div', { class: 'cargando' }, h('span', { class: 'giro' }), texto);
}

function campo(etiqueta, input, ayuda) {
  return h('label', { class: 'campo' }, h('span', {}, etiqueta), input, ayuda ? h('small', {}, ayuda) : null);
}

function mensajeError(e) {
  if (e instanceof SesionVencida) {
    cuenta = null;
    setTimeout(() => ir('#/ingresar'), 1200);
  }
  return e instanceof ErrorApi || e instanceof Error ? e.message : String(e);
}

/** Envía un formulario mostrando el error debajo y bloqueando el botón. */
function alEnviar(form, salida, accion) {
  form.addEventListener('submit', async (ev) => {
    ev.preventDefault();
    const boton = form.querySelector('button[type=submit]');
    salida.replaceChildren();
    if (boton) boton.disabled = true;
    try {
      await accion(new FormData(form));
    } catch (e) {
      poner(salida, aviso(mensajeError(e), 'mal'));
    } finally {
      if (boton) boton.disabled = false;
    }
  });
}

// --- Cuenta ------------------------------------------------------------------

async function cargarCuenta() {
  if (!hayCuenta()) return null;
  if (!cuenta) cuenta = await api('/api/v1/auth/me');
  return cuenta;
}

function vistaIngresar() {
  const salida = h('div');
  const form = h('form', { class: 'tarjeta formulario' },
    campo('Correo', h('input', { name: 'email', type: 'email', autocomplete: 'username', required: true, value: correoPendiente })),
    campo('Contraseña', h('input', { name: 'password', type: 'password', autocomplete: 'current-password', required: true })),
    h('button', { type: 'submit', class: 'boton principal' }, 'Ingresar'),
    salida,
    h('p', { class: 'enlaces' },
      h('a', { href: '#/registro' }, 'Crear cuenta'), ' · ',
      h('a', { href: '#/olvide' }, 'Olvidé mi contraseña'), ' · ',
      h('a', { href: '#/verificar' }, 'Tengo un código')));
  alEnviar(form, salida, async (d) => {
    const email = String(d.get('email')).trim();
    correoPendiente = email;
    try {
      const t = await api('/api/v1/auth/login', {
        metodo: 'POST', auth: false, cuerpo: { email, password: d.get('password') },
      });
      guardarTokens(t);
    } catch (e) {
      if (e.estado === 403) {
        ir('#/verificar');
        return;
      }
      throw e;
    }
    cuenta = null;
    ir('#/inicio');
  });
  mostrar(
    h('section', { class: 'portada' },
      h('img', { src: 'icono-192.png', alt: '', class: 'logo' }),
      h('h1', {}, 'Powerlifting AI'),
      h('p', {}, 'Evaluación técnica de sentadilla, press de banca y peso muerto con la cámara del teléfono.')),
    h('main', { class: 'contenido' }, form,
      h('p', { class: 'nota neutro' }, 'Usa la misma cuenta que en la app Android.')),
  );
}

async function vistaRegistro() {
  mostrar(encabezado('Crear cuenta', { volver: '#/ingresar' }), h('main', { class: 'contenido' }, cargando()));
  let consentimiento = { text: '' };
  try {
    consentimiento = await api('/api/v1/auth/consent', { auth: false });
  } catch {
    // Se muestra el formulario aunque no cargue el texto.
  }
  const salida = h('div');
  const hoy = new Date().toISOString().slice(0, 10);
  const form = h('form', { class: 'tarjeta formulario' },
    h('div', { class: 'fila2' },
      campo('Nombre', h('input', { name: 'first_name', required: true, maxlength: 80, autocomplete: 'given-name' })),
      campo('Apellido', h('input', { name: 'last_name', required: true, maxlength: 80, autocomplete: 'family-name' }))),
    campo('Correo', h('input', { name: 'email', type: 'email', required: true, autocomplete: 'email' })),
    campo('Teléfono (opcional)', h('input', { name: 'phone', type: 'tel', autocomplete: 'tel', placeholder: '+593...' })),
    campo('Contraseña', h('input', {
      name: 'password', type: 'password', required: true, minlength: 10, maxlength: 128, autocomplete: 'new-password',
    }), 'Mínimo 10 caracteres, con letras y números.'),
    h('div', { class: 'fila2' },
      campo('Fecha de nacimiento', h('input', { name: 'birth_date', type: 'date', required: true, max: hoy })),
      campo('Sexo de competencia', h('select', { name: 'sex', required: true },
        h('option', { value: '' }, 'Elegir'), h('option', { value: 'F' }, 'Femenino'), h('option', { value: 'M' }, 'Masculino')))),
    h('div', { class: 'fila2' },
      campo('Estatura (cm)', h('input', { name: 'height_cm', type: 'number', min: 100, max: 230, step: '0.1', required: true, inputmode: 'decimal' })),
      campo('Peso corporal (kg)', h('input', { name: 'weight_kg', type: 'number', min: 30, max: 250, step: '0.1', required: true, inputmode: 'decimal' }))),
    h('div', { class: 'fila2' },
      campo('Modalidad', h('select', { name: 'modality' },
        h('option', { value: 'raw' }, 'Raw (clásico)'), h('option', { value: 'equipado' }, 'Equipado'))),
      campo('Club (opcional)', h('input', { name: 'club', maxlength: 120 }))),
    consentimiento.text ? h('details', { class: 'consentimiento' },
      h('summary', {}, 'Leer el tratamiento de datos'), h('p', {}, consentimiento.text)) : null,
    h('label', { class: 'casilla' }, h('input', { type: 'checkbox', name: 'consent', required: true }),
      'Acepto el tratamiento de mis datos (obligatorio).'),
    h('label', { class: 'casilla' }, h('input', { type: 'checkbox', name: 'research_consent' }),
      'Acepto el uso anónimo de mis resultados en la investigación (opcional).'),
    h('button', { type: 'submit', class: 'boton principal' }, 'Crear cuenta'),
    salida);
  alEnviar(form, salida, async (d) => {
    const email = String(d.get('email')).trim();
    const club = String(d.get('club') || '').trim();
    await api('/api/v1/auth/register', {
      metodo: 'POST',
      auth: false,
      cuerpo: {
        first_name: d.get('first_name'), last_name: d.get('last_name'), email,
        phone: String(d.get('phone') || '').trim() || null, password: d.get('password'),
        consent: d.get('consent') === 'on', research_consent: d.get('research_consent') === 'on',
        weight_kg: Number(d.get('weight_kg')),
        profile: {
          birth_date: d.get('birth_date'), sex: d.get('sex'), height_cm: Number(d.get('height_cm')),
          modality: d.get('modality'), club: club || null,
        },
      },
    });
    correoPendiente = email;
    ir('#/verificar');
  });
  mostrar(encabezado('Crear cuenta', { volver: '#/ingresar' }), h('main', { class: 'contenido' }, form));
}

function vistaVerificar() {
  const salida = h('div');
  const form = h('form', { class: 'tarjeta formulario' },
    h('p', {}, 'Escribe el código de 6 dígitos que llegó a tu correo (revisa también la carpeta de spam).'),
    campo('Correo', h('input', { name: 'email', type: 'email', required: true, value: correoPendiente })),
    campo('Código', h('input', {
      name: 'code', required: true, pattern: '[0-9]{6}', inputmode: 'numeric', autocomplete: 'one-time-code', maxlength: 6,
    })),
    h('button', { type: 'submit', class: 'boton principal' }, 'Verificar'),
    h('button', { type: 'button', class: 'boton', onclick: reenviar }, 'Enviar otro código'),
    salida);
  async function reenviar() {
    const email = form.elements.email.value.trim();
    if (!email) return;
    poner(salida, cargando('Enviando...'));
    try {
      const r = await api('/api/v1/auth/resend-code', { metodo: 'POST', auth: false, cuerpo: { email } });
      poner(salida, aviso(r.detail, 'ok'));
    } catch (e) {
      poner(salida, aviso(mensajeError(e), 'mal'));
    }
  }
  alEnviar(form, salida, async (d) => {
    const t = await api('/api/v1/auth/verify', {
      metodo: 'POST', auth: false, cuerpo: { email: String(d.get('email')).trim(), code: d.get('code') },
    });
    guardarTokens(t);
    cuenta = null;
    ir('#/inicio');
  });
  mostrar(encabezado('Verificar correo', { volver: '#/ingresar' }), h('main', { class: 'contenido' }, form));
}

function vistaOlvide() {
  const salida = h('div');
  const pedir = h('form', { class: 'tarjeta formulario' },
    h('p', {}, 'Te enviaremos un código para crear una contraseña nueva.'),
    campo('Correo', h('input', { name: 'email', type: 'email', required: true, value: correoPendiente })),
    h('button', { type: 'submit', class: 'boton principal' }, 'Enviar código'));
  const salida2 = h('div');
  const cambiar = h('form', { class: 'tarjeta formulario' },
    campo('Código', h('input', { name: 'code', required: true, pattern: '[0-9]{6}', inputmode: 'numeric', maxlength: 6 })),
    campo('Contraseña nueva', h('input', { name: 'new_password', type: 'password', required: true, minlength: 10, autocomplete: 'new-password' }),
      'Mínimo 10 caracteres, con letras y números.'),
    h('button', { type: 'submit', class: 'boton principal' }, 'Cambiar contraseña'),
    salida2);
  alEnviar(pedir, salida, async (d) => {
    correoPendiente = String(d.get('email')).trim();
    const r = await api('/api/v1/auth/password/forgot', { metodo: 'POST', auth: false, cuerpo: { email: correoPendiente } });
    poner(salida, aviso(r.detail, 'ok'));
  });
  alEnviar(cambiar, salida2, async (d) => {
    const email = pedir.elements.email.value.trim();
    const r = await api('/api/v1/auth/password/reset', {
      metodo: 'POST', auth: false, cuerpo: { email, code: d.get('code'), new_password: d.get('new_password') },
    });
    poner(salida2, aviso(r.detail, 'ok'));
    correoPendiente = email;
    setTimeout(() => ir('#/ingresar'), 1500);
  });
  mostrar(encabezado('Recuperar contraseña', { volver: '#/ingresar' }),
    h('main', { class: 'contenido' }, pedir, salida, cambiar));
}

async function vistaCuenta() {
  mostrar(encabezado('Mi cuenta'), h('main', { class: 'contenido' }, cargando()));
  let yo;
  try {
    cuenta = null;
    yo = await cargarCuenta();
  } catch (e) {
    mostrar(encabezado('Mi cuenta'), h('main', { class: 'contenido' }, aviso(mensajeError(e), 'mal')));
    return;
  }
  const p = yo.profile || {};
  const salidaPeso = h('div');
  const formPeso = h('form', { class: 'formulario en-linea' },
    campo('Peso corporal (kg)', h('input', {
      name: 'weight_kg', type: 'number', min: 30, max: 250, step: '0.1', required: true, inputmode: 'decimal', value: yo.weight_kg ?? '',
    })),
    h('button', { type: 'submit', class: 'boton' }, 'Guardar'));
  alEnviar(formPeso, salidaPeso, async (d) => {
    cuenta = await api('/api/v1/auth/me/weight', { metodo: 'POST', cuerpo: { weight_kg: Number(d.get('weight_kg')) } });
    poner(salidaPeso, aviso('Peso corporal guardado.', 'ok'));
  });
  const salidaBorrar = h('div');
  const formBorrar = h('form', { class: 'formulario' },
    h('p', {}, 'Elimina tu cuenta, tu perfil, tus sesiones y los pesos anotados. No se puede deshacer.'),
    campo('Contraseña', h('input', { name: 'password', type: 'password', required: true, autocomplete: 'current-password' })),
    h('button', { type: 'submit', class: 'boton peligro' }, 'Eliminar mi cuenta y mis datos'),
    salidaBorrar);
  alEnviar(formBorrar, salidaBorrar, async (d) => {
    await api('/api/v1/auth/me', { metodo: 'DELETE', cuerpo: { password: d.get('password') } });
    borrarTokens();
    cuenta = null;
    ir('#/ingresar');
  });
  const filas = [
    ['Nombre', `${yo.first_name} ${yo.last_name}`], ['Correo', yo.email], ['Teléfono', yo.phone || '—'],
    ['Edad', p.age ?? '—'], ['Sexo de competencia', p.sex === 'F' ? 'Femenino' : p.sex === 'M' ? 'Masculino' : '—'],
    ['Estatura', p.height_cm ? `${p.height_cm} cm` : '—'], ['Modalidad', p.modality || '—'], ['Club', p.club || '—'],
  ];
  mostrar(encabezado('Mi cuenta'), h('main', { class: 'contenido' },
    h('section', { class: 'tarjeta' }, h('dl', { class: 'datos' }, filas.map(([k, v]) => [h('dt', {}, k), h('dd', {}, v)]))),
    h('section', { class: 'tarjeta' }, formPeso, salidaPeso,
      yo.weight_measured_at ? h('small', { class: 'tenue' }, `Último registro: ${fecha(yo.weight_measured_at)}`) : null),
    h('button', {
      class: 'boton',
      onclick: async () => {
        await cerrarSesion();
        cuenta = null;
        ir('#/ingresar');
      },
    }, 'Cerrar sesión en todos los dispositivos'),
    h('details', { class: 'tarjeta' }, h('summary', {}, 'Eliminar mi cuenta'), formBorrar)));
}

// --- Inicio --------------------------------------------------------------------

async function vistaInicio() {
  mostrar(encabezado('Powerlifting AI', { volver: null }), h('main', { class: 'contenido' }, cargando()));
  let yo;
  try {
    yo = await cargarCuenta();
  } catch (e) {
    mostrar(encabezado('Powerlifting AI', { volver: null }), h('main', { class: 'contenido' }, aviso(mensajeError(e), 'mal'),
      h('button', { class: 'boton', onclick: () => ir('#/inicio') }, 'Reintentar')));
    return;
  }
  const red = configuracionRed();
  mostrar(
    encabezado('Powerlifting AI', {
      volver: null,
      acciones: [h('a', { class: 'boton chico', href: '#/cuenta' }, yo ? yo.first_name : 'Cuenta')],
    }),
    h('main', { class: 'contenido' },
      h('h2', {}, 'Analizar una serie'),
      h('div', { class: 'ejercicios' },
        Object.entries(EJERCICIOS).map(([id, nombre]) => h('a', { class: `ejercicio ej-${id}`, href: `#/sesion/${id}` },
          h('strong', {}, nombre), h('span', {}, 'Empezar')))),
      h('div', { class: 'menu' },
        h('a', { class: 'boton', href: '#/historial' }, 'Historial'),
        h('a', { class: 'boton', href: '#/progreso' }, 'Mi progreso')),
      h('section', { class: 'tarjeta consejos' },
        h('h3', {}, 'Antes de empezar'),
        h('ul', {},
          h('li', {}, 'Coloca el teléfono fijo, de perfil, con el cuerpo completo a la vista.'),
          h('li', {}, 'Quédate quieto unos 2 s en la posición inicial: luego empieza el conteo.'),
          h('li', {}, 'Mantén la pantalla encendida y esta página abierta durante la serie.'))),
      red.seguro ? aviso('Por internet el servidor analiza menos imágenes por segundo que en la Wi-Fi del gimnasio, '
        + 'y en imágenes más pequeñas. El conteo y los criterios son experimentales y los umbrales están sin validar.', 'neutro') : null,
      !window.isSecureContext ? aviso('La cámara solo funciona abriendo la dirección https:// del servidor.', 'mal') : null,
    ),
  );
}

// --- Sesión en vivo ----------------------------------------------------------

async function vistaSesion(ejercicio) {
  if (!EJERCICIOS[ejercicio]) {
    ir('#/inicio');
    return;
  }
  const video = h('video', { autoplay: true, muted: true, playsinline: true });
  const lienzo = h('canvas', { class: 'esqueleto' });
  const marco = h('div', { class: 'marco' }, video, lienzo);
  const estado = h('div', { class: 'estado-conexion' });
  const panel = h('section', { class: 'panel-vivo' });
  const error = h('div');
  const botonFin = h('button', { class: 'boton peligro', onclick: finalizar }, 'Finalizar');
  const botonCamara = h('button', { class: 'boton chico', onclick: () => s.cambiarCamara().catch((e) => poner(error, aviso(e.message, 'mal'))) }, 'Cambiar cámara');
  mostrar(
    encabezado(EJERCICIOS[ejercicio], { volver: '#/inicio', acciones: [botonFin] }),
    h('main', { class: 'vivo' }, estado, error, h('div', { class: 'zona-camara' }, marco), botonCamara, panel),
  );

  const s = new SesionEnVivo({ ejercicio, video, alCambiar: () => pintar() });
  sesionActiva = s;
  let finalizando = false;

  function ajustarMarco() {
    if (!video.videoWidth) return;
    const relacion = video.videoWidth / video.videoHeight;
    const altoMax = Math.max(220, window.innerHeight * 0.55);
    const ancho = Math.min(marco.parentElement.clientWidth, altoMax * relacion);
    marco.style.width = `${ancho}px`;
    marco.style.height = `${ancho / relacion}px`;
    marco.classList.toggle('espejo', s.camara === 'front');
  }
  video.addEventListener('loadedmetadata', ajustarMarco);
  window.addEventListener('resize', ajustarMarco);

  function pintar() {
    if (sesionActiva !== s) return;
    ajustarMarco();
    const textos = {
      listo: ['Conectado', 'ok'], conectando: ['Conectando...', 'aviso'], reconectando: ['Reconectando...', 'aviso'],
      error: ['Error de conexión', 'mal'], desconectado: ['Desconectado', 'neutro'],
    };
    const [t, c] = textos[s.estado] || [s.estado, 'neutro'];
    poner(estado, h('span', { class: `led ${c}` }), t,
      h('span', { class: 'tenue' }, ` · ${s.fps.toFixed(1)} fps · ${s.latenciaMs.toFixed(0)} ms`
        + `${s.perdidos ? ` · perdidos ${s.perdidos}` : ''}`));
    if (s.mensajeError && s.estado !== 'listo') poner(error, aviso(s.mensajeError, s.estado === 'error' ? 'mal' : 'aviso'));
    else error.replaceChildren();
    dibujarEsqueleto(lienzo, marco, s.ultimo, s.info);
    pintarPanel(panel, ejercicio, s);
  }

  async function finalizar() {
    if (finalizando) return;
    finalizando = true;
    botonFin.disabled = true;
    botonFin.textContent = 'Guardando...';
    const resumen = await s.detener();
    sesionActiva = null;
    window.removeEventListener('resize', ajustarMarco);
    ultimoResultado = { ejercicio, resumen, sessionId: s.info ? s.info.session_id : null, repeticiones: s.repeticiones };
    ir('#/resultados');
  }

  try {
    await s.iniciar();
  } catch (e) {
    poner(error, aviso(e.message, 'mal'));
  }
  pintar();
}

function dibujarEsqueleto(lienzo, marco, r, info) {
  const dpr = window.devicePixelRatio || 1;
  const w = marco.clientWidth;
  const alto = marco.clientHeight;
  if (lienzo.width !== Math.round(w * dpr)) lienzo.width = Math.round(w * dpr);
  if (lienzo.height !== Math.round(alto * dpr)) lienzo.height = Math.round(alto * dpr);
  const ctx = lienzo.getContext('2d');
  ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
  ctx.clearRect(0, 0, w, alto);
  if (!r || !r.detected || !info) return;
  const pts = r.landmarks || {};
  ctx.lineWidth = 3;
  ctx.lineCap = 'round';
  for (const [a, b] of info.connections || []) {
    const p = pts[a];
    const q = pts[b];
    if (!p || !q) continue;
    ctx.strokeStyle = p[3] || q[3] ? 'rgba(29,233,182,0.4)' : 'rgba(29,233,182,0.95)';
    ctx.beginPath();
    ctx.moveTo(p[0] * w, p[1] * alto);
    ctx.lineTo(q[0] * w, q[1] * alto);
    ctx.stroke();
  }
  for (const p of Object.values(pts)) {
    ctx.fillStyle = p[3] ? 'rgba(255,255,255,0.45)' : '#ffffff';
    ctx.beginPath();
    ctx.arc(p[0] * w, p[1] * alto, 4, 0, Math.PI * 2);
    ctx.fill();
  }
}

function pintarPanel(panel, ejercicio, s) {
  const r = s.ultimo;
  if (!r) {
    poner(panel, s.estado === 'listo'
      ? h('p', { class: 'tenue' }, 'Esperando el primer resultado...')
      : h('p', { class: 'tenue' }, 'Preparando la cámara y la conexión...'));
    return;
  }
  const info = s.info || {};
  const hijos = [];
  hijos.push(h('div', { class: 'fila-reps' },
    h('strong', { class: r.counter_enabled ? 'reps' : 'reps aviso' },
      r.counter_enabled ? `Repeticiones: ${r.reps}` : 'Conteo sin calibrar'),
    h('span', { class: 'chip' }, `Fase: ${FASES[r.phase] || r.phase}`)));
  if (r.counter_enabled && info.counter_status === 'experimental') {
    hijos.push(h('small', { class: 'aviso-texto' }, 'Conteo experimental (umbrales no validados)'));
  }
  if (r.counter_enabled && r.rep_state === 'esperando') {
    hijos.push(aviso(textoEspera(ejercicio, info.counter_arm_s || 0), 'ok'));
  } else if (r.counter_enabled) {
    hijos.push(h('div', { class: 'estados-rep' }, ESTADOS_REPETICION.map(([id, nombre]) => h('span', { class: id === r.rep_state ? 'activo' : '' }, nombre))));
  }
  if (!r.detected) hijos.push(aviso('No se detecta a la persona', 'aviso'));
  hijos.push(h('div', { class: 'metricas' }, (METRICAS[ejercicio] || []).map(([clave, nombre, unidad, dec]) => h('div', { class: 'metrica' },
    h('span', {}, nombre), h('strong', {}, formatear(r.metrics ? r.metrics[clave] : null, unidad, dec))))));
  for (const m of r.feedback || []) hijos.push(h('p', { class: 'retro' }, `• ${m}`));
  poner(panel, ...hijos);
}

// --- Resultados y detalle de sesión -----------------------------------------

function tarjetaRepeticion(rep, abierta = false) {
  const conteo = {};
  for (const r of rep.rules || []) conteo[r.status] = (conteo[r.status] || 0) + 1;
  const f = rep.features || {};
  const usadas = new Set((rep.rules || []).map((r) => r.feature));
  const otras = Object.entries(f).filter(([k]) => !usadas.has(k)
    && !['duration_s', 'time_to_critical_point_s', 'time_from_critical_point_s'].includes(k));
  return h('details', { class: 'tarjeta repeticion', open: abierta },
    h('summary', {}, h('strong', {}, `Repetición ${rep.index}`),
      h('span', { class: 'conteo-estados' }, Object.entries(conteo).map(([e, n]) => {
        const [nombre, clase] = ESTADOS_REGLA[e] || [e, 'neutro'];
        return h('span', { class: `insignia ${clase}` }, `${n} ${nombre.toLowerCase()}`);
      }))),
    f.time_to_critical_point_s !== undefined ? h('p', { class: 'tenue' },
      `Tempo: ${formatear(f.time_to_critical_point_s, 's', 2)} hasta el punto crítico · `
      + `${formatear(f.time_from_critical_point_s, 's', 2)} desde el punto crítico`) : null,
    (rep.rules || []).map(filaRegla),
    otras.length ? h('details', { class: 'otras' }, h('summary', {}, 'Otras medidas'),
      h('dl', { class: 'datos' }, otras.map(([k, v]) => {
        const [nombre, unidad, dec] = CARACTERISTICAS[k] || [k, '', 2];
        return [h('dt', {}, nombre), h('dd', {}, typeof v === 'number' ? formatear(v, unidad, dec) : String(v))];
      }))) : null);
}

function filaRegla(regla) {
  const [nombre, clase] = ESTADOS_REGLA[regla.status] || [regla.status, 'neutro'];
  const [, unidad, dec] = CARACTERISTICAS[regla.feature] || ['', '', 2];
  const medido = typeof regla.value === 'number' ? formatear(regla.value, unidad, dec) : '—';
  let umbral;
  if (regla.threshold === null || regla.threshold === undefined) {
    umbral = regla.draft_reference !== null && regla.draft_reference !== undefined
      ? `Solo referencia: ${formatear(regla.draft_reference, unidad, dec)} (no decide)`
      : 'Sin umbral (solo se mide)';
  } else {
    umbral = `Umbral: ${regla.comparator} ${formatear(regla.threshold, unidad, dec)}`;
  }
  return h('div', { class: 'regla' },
    h('div', { class: 'regla-titulo' }, h('span', {}, regla.description), h('span', { class: `insignia ${clase}` }, nombre)),
    h('small', { class: 'tenue' }, `Medido: ${medido} · ${umbral}`
      + `${regla.threshold_status && regla.threshold_status !== 'validado' && regla.threshold !== null ? ' · umbral sin validar' : ''}`),
    regla.status === 'no_cumple' && regla.message ? h('p', { class: 'retro' }, regla.message) : null);
}

/** Formulario "Registrar peso de la serie" (PUT/DELETE /sessions/{id}/load). */
function formularioPeso(sessionId, carga, repsContadas, alGuardar) {
  const salida = h('div');
  const form = h('form', { class: 'formulario' },
    h('div', { class: 'fila2' },
      campo('Peso de la barra (kg)', h('input', {
        name: 'weight_kg', type: 'number', min: 0.5, max: 600, step: '0.5', required: true, inputmode: 'decimal',
        value: carga ? carga.weight_kg : '',
      })),
      campo('Repeticiones', h('input', {
        name: 'reps', type: 'number', min: 1, max: 50, step: 1, inputmode: 'numeric',
        value: carga && carga.reps_corregidas ? carga.reps : '',
        placeholder: repsContadas ? `${repsContadas} (contadas)` : 'las contadas',
      }))),
    h('div', { class: 'fila2' },
      campo('RPE (opcional)', h('input', { name: 'rpe', type: 'number', min: 1, max: 10, step: '0.5', inputmode: 'decimal', value: carga && carga.rpe ? carga.rpe : '' })),
      campo('Notas (opcional)', h('input', { name: 'notes', maxlength: 200, value: carga && carga.notes ? carga.notes : '' }))),
    h('div', { class: 'botones' },
      h('button', { type: 'submit', class: 'boton principal' }, carga ? 'Actualizar peso' : 'Guardar peso'),
      carga ? h('button', {
        type: 'button',
        class: 'boton',
        onclick: async () => {
          try {
            await api(`/api/v1/sessions/${encodeURIComponent(sessionId)}/load`, { metodo: 'DELETE' });
            alGuardar(null);
          } catch (e) {
            poner(salida, aviso(mensajeError(e), 'mal'));
          }
        },
      }, 'Quitar peso') : null),
    salida);
  alEnviar(form, salida, async (d) => {
    const cuerpo = { weight_kg: Number(d.get('weight_kg')) };
    if (d.get('reps')) cuerpo.reps = Number(d.get('reps'));
    if (d.get('rpe')) cuerpo.rpe = Number(d.get('rpe'));
    if (String(d.get('notes') || '').trim()) cuerpo.notes = String(d.get('notes')).trim();
    const nueva = await api(`/api/v1/sessions/${encodeURIComponent(sessionId)}/load`, { metodo: 'PUT', cuerpo });
    alGuardar(nueva);
  });
  return form;
}

function bloquePeso(sessionId, carga, repsContadas) {
  const caja = h('section', { class: 'tarjeta' });
  function pintar(c, recienGuardado = false) {
    poner(caja,
      h('h3', {}, 'Peso de la serie'),
      c ? h('p', { class: 'resaltado' }, `${formatear(c.weight_kg, 'kg', 1)} × ${c.reps ?? '—'} rep.`
        + `${c.rpe ? ` · RPE ${c.rpe}` : ''}${c.rm_estimado ? ` · 1RM estimado ${formatear(c.rm_estimado, 'kg', 1)}` : ''}`) : null,
      recienGuardado ? aviso('Guardado. Lo verás en Mi progreso, en la gráfica "Peso utilizado".', 'ok') : null,
      formularioPeso(sessionId, c, repsContadas, (nueva) => pintar(nueva, true)));
  }
  pintar(carga);
  return caja;
}

function vistaResultados() {
  const r = ultimoResultado;
  if (!r) {
    ir('#/historial');
    return;
  }
  const resumen = r.resumen;
  const reps = resumen && resumen.reps ? resumen.reps : r.repeticiones;
  const nombre = EJERCICIOS[r.ejercicio];
  mostrar(
    encabezado(`Resultados · ${nombre}`),
    h('main', { class: 'contenido' },
      !resumen ? aviso('No llegó el resumen del servidor (conexión lenta o cortada). Se muestran las repeticiones recibidas; '
        + 'la sesión queda guardada en el historial.', 'aviso') : null,
      h('section', { class: 'tarjeta resumen' },
        h('div', { class: 'cifra' }, h('strong', {}, String(resumen ? resumen.repetitions : reps.length)), h('span', {}, 'repeticiones')),
        resumen ? h('div', { class: 'cifra' }, h('strong', {}, porcentaje(resumen.detection_rate)), h('span', {}, 'persona detectada')) : null,
        resumen ? h('div', { class: 'cifra' }, h('strong', {}, `${resumen.duration_s ?? '—'} s`), h('span', {}, 'duración')) : null),
      resumen && resumen.counter_status === 'experimental' ? aviso('Conteo experimental: umbrales sin validar.', 'neutro') : null,
      r.sessionId ? bloquePeso(r.sessionId, null, resumen ? resumen.repetitions : reps.length) : null,
      reps.length ? reps.map((rep, i) => tarjetaRepeticion(rep, i === 0)) : aviso('No se completó ninguna repetición.', 'aviso'),
      h('div', { class: 'botones' },
        h('a', { class: 'boton principal', href: `#/sesion/${r.ejercicio}` }, 'Otra serie'),
        h('a', { class: 'boton', href: '#/inicio' }, 'Inicio'))),
  );
}

async function vistaHistorial() {
  mostrar(encabezado('Historial'), h('main', { class: 'contenido' }, cargando()));
  let lista;
  try {
    lista = await api('/api/v1/sessions?limit=200');
  } catch (e) {
    mostrar(encabezado('Historial'), h('main', { class: 'contenido' }, aviso(mensajeError(e), 'mal')));
    return;
  }
  mostrar(encabezado('Historial'), h('main', { class: 'contenido' },
    lista.length ? h('ul', { class: 'lista' }, lista.map((s) => h('li', {},
      h('a', { href: `#/historial/${encodeURIComponent(s.id)}` },
        h('strong', {}, EJERCICIOS[s.exercise] || s.exercise),
        h('span', { class: 'tenue' }, fecha(s.started_at)),
        h('span', {}, `${s.repetitions ?? '—'} rep.${s.load ? ` · ${formatear(s.load.weight_kg, 'kg', 1)}` : ''}`)))))
      : aviso('Aún no tienes sesiones. Empieza una desde el inicio.', 'neutro')));
}

async function vistaDetalle(id) {
  mostrar(encabezado('Sesión', { volver: '#/historial' }), h('main', { class: 'contenido' }, cargando()));
  let s;
  try {
    s = await api(`/api/v1/sessions/${encodeURIComponent(id)}`);
  } catch (e) {
    mostrar(encabezado('Sesión', { volver: '#/historial' }), h('main', { class: 'contenido' }, aviso(mensajeError(e), 'mal')));
    return;
  }
  const resumen = s.summary || {};
  mostrar(encabezado(EJERCICIOS[s.exercise] || 'Sesión', { volver: '#/historial' }), h('main', { class: 'contenido' },
    h('p', { class: 'tenue' }, fecha(s.started_at)),
    h('section', { class: 'tarjeta resumen' },
      h('div', { class: 'cifra' }, h('strong', {}, String(resumen.repetitions ?? s.repetitions.length)), h('span', {}, 'repeticiones')),
      resumen.detection_rate !== undefined ? h('div', { class: 'cifra' }, h('strong', {}, porcentaje(resumen.detection_rate)), h('span', {}, 'persona detectada')) : null,
      h('div', { class: 'cifra' }, h('strong', {}, String(s.frames ?? '—')), h('span', {}, 'imágenes analizadas'))),
    bloquePeso(s.id, s.load, resumen.repetitions),
    s.repetitions.length ? s.repetitions.map((rep) => tarjetaRepeticion(rep)) : aviso('Esta sesión no tiene repeticiones.', 'neutro')));
}

// --- Mi progreso ---------------------------------------------------------------

async function vistaProgreso(usuario) {
  const titulo = 'Mi progreso';
  mostrar(encabezado(titulo), h('main', { class: 'contenido' }, cargando()));
  let informe;
  let yo;
  let deportistas = null;
  try {
    yo = await cargarCuenta();
    const q = usuario ? `?user_id=${encodeURIComponent(usuario)}` : '';
    informe = await api(`/api/v1/progress${q}`);
    ultimoInforme = informe;
    if (yo && yo.role === 'admin') deportistas = await api('/api/v1/progress/athletes');
  } catch (e) {
    mostrar(encabezado(titulo), h('main', { class: 'contenido' }, aviso(mensajeError(e), 'mal')));
    return;
  }
  const selector = deportistas ? h('label', { class: 'campo' }, h('span', {}, 'Deportista'),
    h('select', { onchange: (ev) => vistaProgreso(ev.target.value || null) },
      h('option', { value: '' }, 'Mi cuenta'),
      deportistas.filter((d) => d.user_id !== yo.id).map((d) => h('option', {
        value: d.user_id, selected: d.user_id === usuario,
      }, `${d.name} (${d.sessions})`)))) : null;

  const ejercicios = Object.keys(EJERCICIOS).filter((e) => informe.ejercicios[e] || (informe.cargas.ejercicios || {})[e]);
  const contenido = h('div');
  const pestañas = h('div', { class: 'pestanas' });
  let elegido = ejercicios[0];
  function pintar() {
    poner(pestañas, ...ejercicios.map((e) => h('button', {
      class: e === elegido ? 'activa' : '',
      onclick: () => {
        elegido = e;
        pintar();
      },
    }, EJERCICIOS[e])));
    poner(contenido, progresoEjercicio(informe, elegido));
  }
  if (ejercicios.length) pintar();
  mostrar(encabezado(titulo), h('main', { class: 'contenido' },
    selector,
    ejercicios.length ? [pestañas, contenido]
      : aviso('Todavía no hay sesiones para calcular el progreso.', 'neutro'),
    informe.metodo && informe.metodo.nota ? h('p', { class: 'nota neutro' }, informe.metodo.nota) : null));
}

function progresoEjercicio(informe, id) {
  const ej = informe.ejercicios[id];
  const cargas = (informe.cargas.ejercicios || {})[id];
  const m = informe.metodo || {};
  const partes = [];
  if (ej) {
    const t = ej.totales;
    const validas = ej.sesiones.filter((s) => s.valida && s.tasa_sin_fallas !== null);
    partes.push(h('section', { class: 'tarjeta' },
      h('h3', {}, 'Técnica: repeticiones sin fallas'),
      h('p', { class: 'tenue' }, `${t.sesiones_validas} de ${t.sesiones} sesiones válidas (mínimo ${m.min_repeticiones_por_sesion ?? 3} repeticiones evaluadas) · `
        + `${t.evaluadas} repeticiones evaluadas`),
      validas.length ? [graficaLineas([{
        nombre: '% sin fallas', clase: 'serie1',
        puntos: validas.map((s) => ({ x: new Date(s.fecha), y: s.tasa_sin_fallas * 100 })),
      }], { yMin: 0, yMax: 100, formatoY: (v) => `${v.toFixed(0)}%` }),
      textoMitades(ej),
      textoTendencia(ej.tendencia.tasa_sin_fallas, 'tasa')]
        : aviso('Aún no hay sesiones válidas: se necesitan al menos '
          + `${m.min_repeticiones_por_sesion ?? 3} repeticiones evaluadas en una sesión.`, 'neutro'),
      t.veredictos_reevaluados ? h('small', { class: 'tenue' },
        `${t.veredictos_reevaluados} veredictos antiguos se recalcularon con los umbrales vigentes.`) : null));
    const reglas = Object.entries(ej.reglas || {});
    if (reglas.length) {
      partes.push(h('section', { class: 'tarjeta' }, h('h3', {}, 'Por criterio'),
        reglas.map(([rid, info]) => {
          const tend = (ej.tendencia.reglas || {})[rid] || {};
          const p1 = ej.mitades.disponible ? ((ej.mitades.primera.reglas || {})[rid] || {}).tasa_falla : null;
          const p2 = ej.mitades.disponible ? ((ej.mitades.segunda.reglas || {})[rid] || {}).tasa_falla : null;
          return h('div', { class: 'regla' },
            h('div', { class: 'regla-titulo' }, h('span', {}, info.descripcion || rid),
              info.solo_referencia ? h('span', { class: 'insignia neutro' }, 'Solo referencia') : null),
            info.solo_referencia ? h('small', { class: 'tenue' }, 'Sin umbral vigente: se mide, sin veredicto.')
              : h('small', { class: 'tenue' }, ej.mitades.disponible
                ? `Fallas: ${porcentaje(p1)} → ${porcentaje(p2)} · ${INTERPRETACION[(tend.tasa_falla || {}).interpretacion] || 'Datos insuficientes'}`
                : `Tendencia: ${INTERPRETACION[(tend.tasa_falla || {}).interpretacion] || 'Datos insuficientes'}`));
        })));
    }
  }
  partes.push(bloqueCargas(cargas, informe.cargas.metodo || {}));
  const disp = partesDisponibles(informe, id);
  if (disp.tecnica || disp.pesos) {
    partes.push(h('a', { class: 'boton principal', href: `#/historia/${id}` }, 'Compartir historia'));
  }
  return h('div', { class: 'columna' }, partes);
}

function textoMitades(ej) {
  const mt = ej.mitades;
  if (!mt.disponible) return h('p', { class: 'tenue' }, mt.motivo || 'Comparación no disponible.');
  return h('p', { class: 'resaltado' },
    `Primeras ${mt.primera.sesiones} sesiones: ${porcentaje(mt.primera.tasa_sin_fallas)} sin fallas → `
    + `últimas ${mt.segunda.sesiones}: ${porcentaje(mt.segunda.tasa_sin_fallas)}`);
}

function textoTendencia(t, tipo) {
  if (!t) return null;
  if (!t.disponible) return h('p', { class: 'tenue' }, `Tendencia: ${t.motivo || 'datos insuficientes'}`);
  const pend = t.pendiente_por_semana;
  const valor = tipo === 'tasa' ? `${(pend * 100).toFixed(1)} puntos por semana` : `${pend.toFixed(2)} por semana`;
  const partes = [`Tendencia: ${INTERPRETACION[t.interpretacion] || t.interpretacion} (${valor})`];
  if (t.proyeccion && t.proyeccion.disponible && tipo === 'tasa') {
    const p = t.proyeccion;
    partes.push(` · Proyección al ${dia(p.fecha).toLocaleDateString('es-EC')}: ${porcentaje(p.valor)} (IP 95 %: ${porcentaje(p.ip95[0])}–${porcentaje(p.ip95[1])})`);
  }
  return h('p', {}, partes.join(''), h('small', { class: 'tenue bloque' }, 'Experimental: describe los datos, no es una predicción validada.'));
}

/** Fecha "AAAA-MM-DD" (día local, sin hora) como Date al mediodía. */
function dia(texto) {
  return new Date(`${String(texto).slice(0, 10)}T12:00:00`);
}

function bloqueCargas(c, metodo) {
  if (!c) {
    return h('section', { class: 'tarjeta' }, h('h3', {}, 'Peso utilizado'),
      h('p', { class: 'tenue' }, 'Aún no anotaste pesos en este ejercicio. Anótalo en el historial, dentro de cada sesión.'));
  }
  const series = [{
    nombre: 'Carga máxima', clase: 'serie2', puntos: c.dias.map((d) => ({ x: dia(d.fecha), y: d.carga_max })),
  }];
  const conRm = c.dias.filter((d) => d.rm_estimado !== null && d.rm_estimado !== undefined);
  if (conRm.length) {
    series.push({ nombre: '1RM estimado', clase: 'serie3', discontinua: true, puntos: conRm.map((d) => ({ x: dia(d.fecha), y: d.rm_estimado })) });
  }
  return h('section', { class: 'tarjeta' },
    h('h3', {}, 'Peso utilizado'),
    h('p', { class: 'leyenda' }, h('span', { class: 'muestra serie2' }), 'Carga máxima del día',
      conRm.length ? [h('span', { class: 'muestra serie3' }), '1RM estimado'] : null),
    graficaLineas(series, { formatoY: (v) => `${v.toFixed(0)}` }),
    h('dl', { class: 'datos' },
      h('dt', {}, 'Mejor carga'), h('dd', {}, `${formatear(c.mejor_carga.kg, 'kg', 1)} (${dia(c.mejor_carga.fecha).toLocaleDateString('es-EC')})`),
      c.mejor_rm_estimado ? [h('dt', {}, 'Mejor 1RM estimado'), h('dd', {}, `${formatear(c.mejor_rm_estimado.kg, 'kg', 1)}`)] : null,
      c.cambio_carga_max !== null && c.cambio_carga_max !== undefined
        ? [h('dt', {}, 'Cambio de carga máxima'), h('dd', {}, `${c.cambio_carga_max > 0 ? '+' : ''}${formatear(c.cambio_carga_max, 'kg', 1)}`)] : null,
      h('dt', {}, 'Sesiones con peso'), h('dd', {}, String(c.sesiones_con_peso))),
    metodo.nota ? h('small', { class: 'tenue' }, metodo.nota) : null);
}

// --- Historia para redes sociales (complemento) ----------------------------

async function vistaHistoria(id) {
  const volver = '#/progreso';
  mostrar(encabezado('Compartir historia', { volver }), h('main', { class: 'contenido' }, cargando()));
  let informe = ultimoInforme;
  try {
    if (!informe) informe = await api('/api/v1/progress');
  } catch (e) {
    mostrar(encabezado('Compartir historia', { volver }), h('main', { class: 'contenido' }, aviso(mensajeError(e), 'mal')));
    return;
  }
  const disp = partesDisponibles(informe, id);
  if (!EJERCICIOS[id] || (!disp.tecnica && !disp.pesos)) {
    mostrar(encabezado('Compartir historia', { volver }), h('main', { class: 'contenido' },
      aviso('Aún no hay datos para armar la historia de este ejercicio.', 'neutro')));
    return;
  }
  const opciones = { tecnica: disp.tecnica, pesos: disp.pesos };
  let foto = null;
  let archivo = null;
  const lienzo = h('canvas', { class: 'vista-historia', 'aria-label': 'Vista previa de la historia' });
  const salida = h('div');
  const botonCompartir = h('button', { class: 'boton principal', onclick: compartir, disabled: true }, 'Compartir');
  const botonGuardar = h('a', { class: 'boton', download: `historia-${id}.png` }, 'Guardar imagen');

  function casilla(clave, texto, habilitada) {
    return h('label', { class: 'casilla' }, h('input', {
      type: 'checkbox', checked: opciones[clave], disabled: !habilitada,
      onchange: (ev) => {
        opciones[clave] = ev.target.checked;
        if (!opciones.tecnica && !opciones.pesos) {
          opciones[clave] = true;
          ev.target.checked = true;
        }
        pintar();
      },
    }), texto, habilitada ? null : h('small', { class: 'tenue' }, ' (sin datos)'));
  }

  const entradaFoto = h('input', {
    type: 'file', accept: 'image/*', class: 'oculto',
    onchange: async (ev) => {
      const f = ev.target.files && ev.target.files[0];
      if (!f) return;
      try {
        foto = await cargarImagen(f);
        pintar();
      } catch {
        poner(salida, aviso('No se pudo abrir esa foto. Prueba con otra (JPG o PNG).', 'mal'));
      }
    },
  });

  function pintar() {
    dibujarHistoria(lienzo, datosHistoria(informe, id, opciones), foto);
    archivo = null;
    botonCompartir.disabled = true;
    // Se prepara el archivo antes del toque: Safari solo abre "Compartir"
    // si se llama justo al tocar el botón.
    lienzo.toBlob((blob) => {
      if (!blob) return;
      archivo = new File([blob], `historia-${id}.png`, { type: 'image/png' });
      if (botonGuardar.href) URL.revokeObjectURL(botonGuardar.href);
      botonGuardar.href = URL.createObjectURL(blob);
      botonCompartir.disabled = false;
    }, 'image/png');
  }

  async function compartir() {
    if (!archivo) return;
    const datos = { files: [archivo], title: 'Powerlifting AI' };
    if (navigator.canShare && navigator.canShare(datos)) {
      try {
        await navigator.share(datos);
      } catch (e) {
        if (e && e.name !== 'AbortError') poner(salida, aviso('No se pudo compartir. Usa "Guardar imagen".', 'aviso'));
      }
    } else {
      poner(salida, aviso('Este navegador no permite compartir archivos. Usa "Guardar imagen" y súbela desde la galería.', 'aviso'));
    }
  }

  mostrar(encabezado(`Historia · ${EJERCICIOS[id]}`, { volver }), h('main', { class: 'contenido' },
    h('section', { class: 'tarjeta formulario' },
      h('strong', {}, 'Qué mostrar'),
      casilla('tecnica', 'Técnica (repeticiones sin fallas)', disp.tecnica),
      casilla('pesos', 'Peso utilizado', disp.pesos),
      h('strong', {}, 'Fondo'),
      h('div', { class: 'botones' },
        h('button', { type: 'button', class: 'boton', onclick: () => entradaFoto.click() }, 'Elegir o tomar foto'),
        h('button', { type: 'button', class: 'boton', onclick: () => { foto = null; entradaFoto.value = ''; pintar(); } }, 'Sin foto')),
      entradaFoto),
    h('div', { class: 'marco-historia' }, lienzo),
    h('div', { class: 'botones' }, botonCompartir, botonGuardar),
    salida,
    h('p', { class: 'nota neutro' }, 'La historia usa solo las cifras de Mi progreso. Por ahora la versión web comparte '
      + 'imagen (con o sin foto); el fondo de video está solo en la app Android.')));
  pintar();
}

function cargarImagen(archivo) {
  return new Promise((resolver, rechazar) => {
    const url = URL.createObjectURL(archivo);
    const img = new Image();
    img.onload = () => resolver(img);
    img.onerror = () => {
      URL.revokeObjectURL(url);
      rechazar(new Error('imagen'));
    };
    img.src = url;
  });
}

// --- Enrutador -----------------------------------------------------------------

const PUBLICAS = new Set(['ingresar', 'registro', 'verificar', 'olvide']);

function enrutar() {
  if (sesionActiva) {
    sesionActiva.liberar();
    sesionActiva = null;
  }
  const partes = location.hash.replace(/^#\/?/, '').split('/').map(decodeURIComponent);
  const ruta = partes[0] || 'inicio';
  if (!PUBLICAS.has(ruta) && !hayCuenta()) {
    vistaIngresar();
    return;
  }
  const vistas = {
    ingresar: vistaIngresar,
    registro: vistaRegistro,
    verificar: vistaVerificar,
    olvide: vistaOlvide,
    inicio: vistaInicio,
    cuenta: vistaCuenta,
    sesion: () => vistaSesion(partes[1]),
    resultados: vistaResultados,
    historial: () => (partes[1] ? vistaDetalle(partes[1]) : vistaHistorial()),
    progreso: () => vistaProgreso(null),
    historia: () => vistaHistoria(partes[1]),
  };
  (vistas[ruta] || vistaInicio)();
}

window.addEventListener('hashchange', enrutar);
enrutar();
