// Historia para redes sociales (complemento, fuera del alcance de la tesis).
// Misma tarjeta que la app Android (mobile/lib/compartir/tarjeta_historia.dart):
// 360 × 640 puntos dibujados a 1080 × 1920 píxeles, solo con cifras que ya
// calcula /api/v1/progress. Si falta un dato, esa parte no aparece.

import { EJERCICIOS, INTERPRETACION } from './textos.js';

export const ANCHO = 360;
export const ALTO = 640;
const ESCALA = 3;
const C = {
  fondo: '#101827', elevada: '#263449', texto: '#f8fafc', tenue: '#aab8c8', acento: '#13b8a6',
};
const FUENTE = '-apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif';

const pct = (v) => `${(v * 100).toFixed(0)} %`;
const kg = (v) => `${Number.isInteger(v) ? v.toFixed(0) : v.toFixed(1)} kg`;
const dia = (t) => new Date(`${String(t).slice(0, 10)}T12:00:00`);
const dm = (d) => `${String(d.getDate()).padStart(2, '0')}/${String(d.getMonth() + 1).padStart(2, '0')}`;

/** ¿Qué partes puede mostrar la historia de este ejercicio? */
export function partesDisponibles(informe, id) {
  const ej = informe.ejercicios[id];
  const validas = ej ? ej.sesiones.filter((s) => s.valida && s.tasa_sin_fallas !== null) : [];
  return { tecnica: validas.length > 0, pesos: Boolean((informe.cargas.ejercicios || {})[id]) };
}

/** Datos de la historia (espejo de datos_historia.dart). */
export function datosHistoria(informe, id, { tecnica = true, pesos = true } = {}) {
  const ej = informe.ejercicios[id];
  const c = (informe.cargas.ejercicios || {})[id];
  let t = null;
  const validas = ej ? ej.sesiones.filter((s) => s.valida && s.tasa_sin_fallas !== null) : [];
  if (tecnica && ej && validas.length) {
    const tend = ej.tendencia.tasa_sin_fallas || {};
    const mit = ej.mitades || {};
    t = {
      antes: mit.disponible ? mit.primera.tasa_sin_fallas : null,
      despues: mit.disponible ? mit.segunda.tasa_sin_fallas : null,
      porMitad: mit.disponible ? mit.primera.sesiones : 0,
      ultima: validas[validas.length - 1].tasa_sin_fallas,
      serie: validas.map((s) => s.tasa_sin_fallas),
      tendencia: tend.disponible ? INTERPRETACION[tend.interpretacion] : null,
      mejora: tend.disponible && tend.interpretacion === 'mejora',
    };
    if (t.antes === null || t.antes === undefined || t.despues === null || t.despues === undefined) {
      t.antes = null;
      t.despues = null;
    }
  }
  let p = null;
  if (pesos && c && c.dias.length) {
    p = {
      mejorCarga: c.mejor_carga.kg,
      mejorRm: c.mejor_rm_estimado ? c.mejor_rm_estimado.kg : null,
      cambio: c.dias.length > 1 ? c.cambio_carga_max : null,
      primerDia: dia(c.dias[0].fecha),
      serie: c.dias.map((d) => d.carga_max),
    };
  }
  const fechas = [
    ...(ej ? ej.sesiones.map((s) => new Date(s.fecha)) : []),
    ...(c ? c.dias.map((d) => dia(d.fecha)) : []),
  ].sort((a, b) => a - b);
  return {
    ejercicio: EJERCICIOS[id] || id,
    sesiones: ej ? ej.totales.sesiones : (c ? c.sesiones_con_peso : 0),
    desde: fechas[0] || null,
    hasta: fechas[fechas.length - 1] || null,
    tecnica: t,
    peso: p,
  };
}

function periodo(d) {
  const s = `${d.sesiones} ${d.sesiones === 1 ? 'sesión' : 'sesiones'}`;
  if (!d.desde || !d.hasta) return s;
  if (d.desde.toDateString() === d.hasta.toDateString()) return `${s} · ${dm(d.desde)}/${d.desde.getFullYear()}`;
  return `${s} · ${dm(d.desde)} – ${dm(d.hasta)}/${d.hasta.getFullYear()}`;
}

function fuente(ctx, tam, peso = 400) {
  ctx.font = `${peso} ${tam}px ${FUENTE}`;
}

function lineas(ctx, texto, ancho) {
  const palabras = texto.split(' ');
  const out = [];
  let actual = '';
  for (const p of palabras) {
    const prueba = actual ? `${actual} ${p}` : p;
    if (ctx.measureText(prueba).width > ancho && actual) {
      out.push(actual);
      actual = p;
    } else {
      actual = prueba;
    }
  }
  if (actual) out.push(actual);
  return out;
}

function rectRedondo(ctx, x, y, w, h, r) {
  ctx.beginPath();
  ctx.moveTo(x + r, y);
  ctx.arcTo(x + w, y, x + w, y + h, r);
  ctx.arcTo(x + w, y + h, x, y + h, r);
  ctx.arcTo(x, y + h, x, y, r);
  ctx.arcTo(x, y, x + w, y, r);
  ctx.closePath();
}

function miniGrafica(ctx, x, y, w, h, v, minimo, maximo) {
  if (v.length < 2) return;
  let lo = minimo ?? Math.min(...v);
  let hi = maximo ?? Math.max(...v);
  if (hi - lo < 1e-9) {
    lo -= 1;
    hi += 1;
  }
  const o = (i) => [x + 4 + (i / (v.length - 1)) * (w - 8),
    y + h - 4 - ((Math.min(hi, Math.max(lo, v[i])) - lo) / (hi - lo)) * (h - 8)];
  ctx.beginPath();
  ctx.moveTo(o(0)[0], y + h);
  v.forEach((_, i) => ctx.lineTo(...o(i)));
  ctx.lineTo(o(v.length - 1)[0], y + h);
  ctx.closePath();
  ctx.fillStyle = 'rgba(19,184,166,0.2)';
  ctx.fill();
  ctx.beginPath();
  v.forEach((_, i) => (i ? ctx.lineTo(...o(i)) : ctx.moveTo(...o(i))));
  ctx.strokeStyle = C.acento;
  ctx.lineWidth = 2.2;
  ctx.lineJoin = 'round';
  ctx.stroke();
  ctx.beginPath();
  ctx.arc(...o(v.length - 1), 3.5, 0, Math.PI * 2);
  ctx.fillStyle = C.texto;
  ctx.fill();
}

/** Panel con título; `contenido` devuelve su alto y dibuja si `dibujar`. */
function panel(ctx, titulo, contenido) {
  const w = ANCHO - 44;
  const interior = w - 28;
  const alto = 10 + 13 + 6 + contenido(0, 0, interior, false) + 12;
  return {
    alto,
    dibujar(y) {
      ctx.fillStyle = 'rgba(16,24,39,0.7)';
      rectRedondo(ctx, 22, y, w, alto, 14);
      ctx.fill();
      ctx.strokeStyle = 'rgba(19,184,166,0.2)';
      ctx.lineWidth = 1;
      ctx.stroke();
      fuente(ctx, 10, 700);
      ctx.fillStyle = C.acento;
      ctx.textBaseline = 'top';
      ctx.fillText(espaciado(titulo.toUpperCase()), 36, y + 10);
      contenido(36, y + 10 + 13 + 6, interior, true);
    },
  };
}

// Espaciado entre letras sin depender de ctx.letterSpacing (Safari antiguo).
function espaciado(t) {
  return t.split('').join(' ');
}

function bloqueTecnica(ctx, t) {
  return panel(ctx, 'Técnica', (x, y, w, dibujar) => {
    let a = 0;
    if (dibujar) {
      ctx.textBaseline = 'alphabetic';
      if (t.antes !== null) {
        fuente(ctx, 24, 800);
        ctx.fillStyle = C.tenue;
        ctx.fillText(pct(t.antes), x, y + 33);
        const w1 = ctx.measureText(pct(t.antes)).width;
        fuente(ctx, 20, 700);
        ctx.fillText('→', x + w1 + 8, y + 31);
        fuente(ctx, 34, 800);
        ctx.fillStyle = t.despues >= t.antes ? C.acento : C.texto;
        ctx.fillText(pct(t.despues), x + w1 + 36, y + 33);
      } else {
        fuente(ctx, 34, 800);
        ctx.fillStyle = C.texto;
        ctx.fillText(pct(t.ultima), x, y + 33);
      }
    }
    a += 36 + 2;
    fuente(ctx, 10.5);
    const pie = t.antes !== null
      ? `repeticiones sin fallas · primeras ${t.porMitad} vs últimas ${t.porMitad} sesiones`
      : 'repeticiones sin fallas en la última sesión';
    for (const l of lineas(ctx, pie, w)) {
      if (dibujar) {
        ctx.fillStyle = C.tenue;
        ctx.textBaseline = 'top';
        ctx.fillText(l, x, y + a);
      }
      a += 14;
    }
    if (t.serie.length > 1) {
      if (dibujar) miniGrafica(ctx, x, y + a + 8, w, 42, t.serie, 0, 1);
      a += 8 + 42;
    }
    if (t.tendencia) {
      if (dibujar) {
        fuente(ctx, 11, 600);
        ctx.fillStyle = t.mejora ? C.acento : C.tenue;
        ctx.textBaseline = 'top';
        ctx.fillText(`Tendencia: ${t.tendencia}`, x, y + a + 6);
      }
      a += 6 + 14;
    }
    return a;
  });
}

function bloquePeso(ctx, p) {
  const datos = [['Mejor carga', kg(p.mejorCarga), null]];
  if (p.mejorRm !== null) datos.push(['1RM estimado', kg(p.mejorRm), null]);
  if (p.cambio !== null && p.cambio !== undefined) {
    datos.push([`Desde ${dm(p.primerDia)}`, `${p.cambio >= 0 ? '+' : '−'}${kg(Math.abs(p.cambio))}`, p.cambio > 0 ? C.acento : null]);
  }
  return panel(ctx, 'Peso', (x, y, w, dibujar) => {
    if (dibujar) {
      const col = w / datos.length;
      datos.forEach(([clave, valor, color], i) => {
        ctx.textBaseline = 'top';
        fuente(ctx, 19, 800);
        ctx.fillStyle = color || C.texto;
        ctx.fillText(valor, x + i * col, y);
        fuente(ctx, 10);
        ctx.fillStyle = C.tenue;
        ctx.fillText(clave, x + i * col, y + 24);
      });
    }
    let a = 38;
    if (p.serie.length > 1) {
      if (dibujar) miniGrafica(ctx, x, y + a + 8, w, 42, p.serie);
      a += 8 + 42;
    }
    return a;
  });
}

function marca(ctx) {
  ctx.fillStyle = C.acento;
  rectRedondo(ctx, 22, 26, 22, 22, 6);
  ctx.fill();
  // Mancuerna simple.
  ctx.fillStyle = C.fondo;
  ctx.fillRect(27, 33, 3, 8);
  ctx.fillRect(36, 33, 3, 8);
  ctx.fillRect(30, 36, 6, 2);
  fuente(ctx, 12, 800);
  ctx.fillStyle = C.texto;
  ctx.textBaseline = 'middle';
  ctx.fillText(espaciado('POWERLIFTING AI'), 52, 37);
}

/**
 * Dibuja la historia en `lienzo` (1080 × 1920). `foto`: imagen ya cargada
 * (HTMLImageElement o ImageBitmap) o null para el fondo de color.
 */
export function dibujarHistoria(lienzo, datos, foto) {
  lienzo.width = ANCHO * ESCALA;
  lienzo.height = ALTO * ESCALA;
  const ctx = lienzo.getContext('2d');
  ctx.setTransform(ESCALA, 0, 0, ESCALA, 0, 0);
  if (foto) {
    const fw = foto.naturalWidth || foto.width;
    const fh = foto.naturalHeight || foto.height;
    const e = Math.max(ANCHO / fw, ALTO / fh); // recorte "cover" a 9:16
    ctx.drawImage(foto, (ANCHO - fw * e) / 2, (ALTO - fh * e) / 2, fw * e, fh * e);
    const velo = ctx.createLinearGradient(0, 0, 0, ALTO);
    velo.addColorStop(0, 'rgba(0,0,0,0)');
    velo.addColorStop(0.35, 'rgba(0,0,0,0.2)');
    velo.addColorStop(1, 'rgba(0,0,0,0.85)');
    ctx.fillStyle = velo;
    ctx.fillRect(0, 0, ANCHO, ALTO);
  } else {
    const g = ctx.createLinearGradient(0, 0, 0, ALTO);
    g.addColorStop(0, C.elevada);
    g.addColorStop(1, C.fondo);
    ctx.fillStyle = g;
    ctx.fillRect(0, 0, ANCHO, ALTO);
  }
  marca(ctx);

  const bloques = [];
  if (datos.tecnica) bloques.push(bloqueTecnica(ctx, datos.tecnica));
  if (datos.peso) bloques.push(bloquePeso(ctx, datos.peso));
  const altoBloques = bloques.reduce((s, b) => s + b.alto, 0) + (bloques.length > 1 ? 12 : 0);
  const altoContenido = 33 + 4 + 15 + 14 + altoBloques;
  const pie = ALTO - 18 - 12;
  const arriba = 26 + 22;
  const y0 = foto ? pie - 14 - altoContenido : arriba + (pie - arriba - altoContenido) / 3;

  let y = y0;
  ctx.textBaseline = 'top';
  fuente(ctx, 30, 800);
  ctx.fillStyle = C.texto;
  ctx.fillText(datos.ejercicio, 22, y);
  y += 33 + 4;
  fuente(ctx, 12);
  ctx.fillStyle = C.tenue;
  ctx.fillText(periodo(datos), 22, y);
  y += 15 + 14;
  bloques.forEach((b, i) => {
    b.dibujar(y);
    y += b.alto + (i < bloques.length - 1 ? 12 : 0);
  });
  fuente(ctx, 9.5);
  ctx.fillStyle = C.tenue;
  ctx.textBaseline = 'top';
  ctx.fillText('Evaluación técnica experimental con visión artificial', 22, pie);
}
