// Gráficas simples en SVG (sin bibliotecas externas).

const NS = 'http://www.w3.org/2000/svg';

function el(tag, attrs = {}, texto) {
  const e = document.createElementNS(NS, tag);
  for (const [k, v] of Object.entries(attrs)) e.setAttribute(k, String(v));
  if (texto !== undefined) e.textContent = texto;
  return e;
}

/**
 * Gráfica de líneas con eje X de fechas.
 * series: [{ nombre, clase, puntos: [{x: Date, y: number}], discontinua? }]
 * opciones: { yMin, yMax, formatoY(v), alto }
 */
export function graficaLineas(series, opciones = {}) {
  const ancho = 340;
  const alto = opciones.alto || 190;
  const m = { izq: 44, der: 12, arr: 12, aba: 28 };
  const todos = series.flatMap((s) => s.puntos);
  const svg = el('svg', { viewBox: `0 0 ${ancho} ${alto}`, class: 'grafica', role: 'img' });
  if (!todos.length) return svg;
  const xs = todos.map((p) => p.x.getTime());
  let x0 = Math.min(...xs);
  let x1 = Math.max(...xs);
  if (x1 === x0) {
    x0 -= 86400000;
    x1 += 86400000;
  }
  const ys = todos.map((p) => p.y);
  let y0 = opciones.yMin ?? Math.min(...ys);
  let y1 = opciones.yMax ?? Math.max(...ys);
  if (y1 === y0) {
    const pad = Math.max(Math.abs(y0) * 0.1, 1);
    y0 -= pad;
    y1 += pad;
  }
  if (opciones.yMin === undefined) {
    const margen = (y1 - y0) * 0.1;
    y0 -= margen;
    y1 += margen;
  }
  const fx = (x) => m.izq + ((x - x0) / (x1 - x0)) * (ancho - m.izq - m.der);
  const fy = (y) => alto - m.aba - ((y - y0) / (y1 - y0)) * (alto - m.arr - m.aba);
  const formatoY = opciones.formatoY || ((v) => v.toFixed(0));

  for (let i = 0; i <= 4; i += 1) {
    const v = y0 + ((y1 - y0) * i) / 4;
    svg.append(el('line', { x1: m.izq, x2: ancho - m.der, y1: fy(v), y2: fy(v), class: 'rejilla' }));
    svg.append(el('text', { x: m.izq - 6, y: fy(v) + 4, class: 'eje', 'text-anchor': 'end' }, formatoY(v)));
  }
  const fechas = [x0, (x0 + x1) / 2, x1];
  fechas.forEach((t, i) => {
    const d = new Date(t);
    svg.append(el('text', {
      x: fx(t), y: alto - 8, class: 'eje', 'text-anchor': ['start', 'middle', 'end'][i],
    }, d.toLocaleDateString('es-EC', { day: 'numeric', month: 'short' })));
  });

  for (const s of series) {
    const pts = [...s.puntos].sort((a, b) => a.x - b.x);
    if (!pts.length) continue;
    if (pts.length > 1) {
      svg.append(el('polyline', {
        points: pts.map((p) => `${fx(p.x.getTime()).toFixed(1)},${fy(p.y).toFixed(1)}`).join(' '),
        class: `linea ${s.clase || ''} ${s.discontinua ? 'discontinua' : ''}`,
      }));
    }
    for (const p of pts) {
      const c = el('circle', { cx: fx(p.x.getTime()), cy: fy(p.y), r: 3.5, class: `punto ${s.clase || ''}` });
      c.append(el('title', {}, `${p.x.toLocaleDateString('es-EC')}: ${formatoY(p.y)}`));
      svg.append(c);
    }
  }
  return svg;
}
