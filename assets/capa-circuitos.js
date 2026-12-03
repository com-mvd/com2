/* Capa de circuitos por turno y zonas de tareas especiales (03/12/2026), para Reclamos Coordinación.
   - Circuitos: bases/circuitos.json.gz de Supabase Storage (lo sube n8n "contenedoresDiar" a la 1:05; la misma que lee
     mapa-com.html). Viene con geometría EWKB en UTM 21S y se pasa a lat/lng acá.
   - Turnos: planilla del Semáforo de Zona Limpia (tabla zona_limpia_semaforo_planilla, fila 1, columna filas), la misma
     del Asignador. RLS: la leen supervisor y roles superiores; para el resto cargarTurnos falla y la página avisa.
   - Zonas: las tareas especiales de tipo ZONAS del mapa de tareas del repo dashboard (assets/mapa-tareas.html, se arma
     con Desktop/IA/mapa-tareas/build.py). GitHub Pages permite leerlo desde otro origen (sirve también para el local).
   Uso: await CapaCircuitos.cargarCircuitos(); await CapaCircuitos.cargarTurnos(sb); await CapaCircuitos.cargarZonas();
   y después CapaCircuitos.DATA = { circ: {C104: {m, g}}, porTurno: [Set, Set, Set], zonas: [{nombre, coords}] }. */
(function () {
  'use strict';
  const URL_CIRC = 'https://srgduwdvkgqrrmhxpzlx.supabase.co/storage/v1/object/public/bases/circuitos.json.gz';
  const URL_TAREAS = 'https://com-mvd.github.io/dashboard/assets/mapa-tareas.html';
  const TURNOS = ['Matutino', 'Vespertino', 'Nocturno'];
  const COLOR_TURNO = ['#e0a100', '#2f6fd6', '#7b4bc4'];
  const COLOR_ZONAS = '#0d9488';
  const DATA = { circ: {}, porTurno: null, zonas: null };

  /* ── geometría (igual que mapa-com.html) ── */
  function parseWKB(hex) {
    if (typeof hex !== 'string' || hex.length % 2 || !/^[\da-f]+$/i.test(hex)) throw new Error('EWKB hexadecimal inválido');
    const bytes = new Uint8Array(hex.length / 2);
    for (let i = 0; i < bytes.length; i++) bytes[i] = parseInt(hex.slice(i * 2, i * 2 + 2), 16);
    const view = new DataView(bytes.buffer);
    let pos = 0;
    const u32 = little => { const n = view.getUint32(pos, little); pos += 4; return n; };
    const cantidad = (little, minBytes) => { const n = u32(little); if (n > (view.byteLength - pos) / minBytes) throw new Error('EWKB truncado'); return n; };
    function cabecera() {
      const orden = view.getUint8(pos++);
      if (orden !== 0 && orden !== 1) throw new Error('Orden de bytes EWKB inválido');
      const little = orden === 1, tipo = u32(little);
      if ((tipo & 0x20000000) && u32(little) !== 32721) throw new Error('SRID fuera de UTM 21S');
      return { little, tipo: tipo & 0xdfffffff };
    }
    function poligono(little) {
      return Array.from({ length: cantidad(little, 4) }, () => Array.from({ length: cantidad(little, 16) }, () => {
        const x = view.getFloat64(pos, little), y = view.getFloat64(pos + 8, little);
        pos += 16;
        if (!Number.isFinite(x) || !Number.isFinite(y)) throw new Error('Coordenada EWKB inválida');
        return [x, y];
      }));
    }
    const { tipo, little } = cabecera();
    let out;
    if (tipo === 3) out = [poligono(little)];
    else if (tipo === 6) out = Array.from({ length: cantidad(little, 9) }, () => {
      const p = cabecera();
      if (p.tipo !== 3) throw new Error('Componente EWKB distinto de Polygon');
      return poligono(p.little);
    });
    else throw new Error('Tipo de geometría EWKB no admitido');
    if (pos !== view.byteLength) throw new Error('Longitud EWKB inválida');
    return out;
  }
  function utm21sALngLat(x, y) {
    // Transversa de Mercator inversa, Snyder (USGS), ecuaciones 8-17 a 8-25. Devuelve [lng, lat].
    const a = 6378137, f = 1 / 298.257223563, k0 = .9996, grados = 180 / Math.PI;
    const e2 = f * (2 - f), ep2 = e2 / (1 - e2), raiz = Math.sqrt(1 - e2), e1 = (1 - raiz) / (1 + raiz);
    const mu = ((y - 10000000) / k0) / (a * (1 - e2 / 4 - 3 * e2 ** 2 / 64 - 5 * e2 ** 3 / 256));
    const phi1 = mu + (3 * e1 / 2 - 27 * e1 ** 3 / 32) * Math.sin(2 * mu) + (21 * e1 ** 2 / 16 - 55 * e1 ** 4 / 32) * Math.sin(4 * mu)
      + (151 * e1 ** 3 / 96) * Math.sin(6 * mu) + (1097 * e1 ** 4 / 512) * Math.sin(8 * mu);
    const s = Math.sin(phi1), c0 = Math.cos(phi1), tg = Math.tan(phi1);
    const t = tg ** 2, c = ep2 * c0 ** 2, w = 1 - e2 * s ** 2;
    const n = a / Math.sqrt(w), r = a * (1 - e2) / w ** 1.5, d = (x - 500000) / (n * k0);
    const lat = phi1 - (n * tg / r) * (d ** 2 / 2 - (5 + 3 * t + 10 * c - 4 * c ** 2 - 9 * ep2) * d ** 4 / 24
      + (61 + 90 * t + 298 * c + 45 * t ** 2 - 252 * ep2 - 3 * c ** 2) * d ** 6 / 720);
    const lng = (d - (1 + 2 * t + c) * d ** 3 / 6 + (5 - 2 * c + 28 * t - 3 * c ** 2 + 8 * ep2 + 24 * t ** 2) * d ** 5 / 120) / c0;
    return [-57 + lng * grados, lat * grados];
  }
  async function leerBase(url) {
    const res = await fetch(url, { cache: 'no-cache' });   // misma URL + no-cache: Supabase contesta 304 si no cambió
    if (!res.ok) throw new Error('HTTP ' + res.status);
    const bytes = new Uint8Array(await res.arrayBuffer());
    const txt = bytes[0] === 0x1f && bytes[1] === 0x8b
      ? await new Response(new Blob([bytes]).stream().pipeThrough(new DecompressionStream('gzip'))).text()
      : new TextDecoder().decode(bytes);
    return JSON.parse(txt);
  }

  /* ── circuitos: { C104: { m: 'C', g: [[[lng, lat], …], …] } } (g en [lng, lat], como mapa-com) ── */
  async function cargarCircuitos() {
    try {
      const base = await leerBase(URL_CIRC);
      const [C, G, M] = ['circuito', 'geom', 'municipio'].map(n => base.columnas.indexOf(n));
      if ([C, G, M].includes(-1) || !base.registros.length) throw new Error('Base de circuitos incompleta');
      const circ = Object.create(null);
      for (const r of base.registros) {
        const c = String(r[C] ?? '').trim().toUpperCase(), m = String(r[M] ?? '').trim().toUpperCase();
        if (!c) continue;
        const x = circ[c] ??= { m, g: [] };
        for (const p of parseWKB(r[G])) x.g.push(p.map(a => a.map(([e, n]) => utm21sALngLat(e, n))));
      }
      DATA.circ = circ;
    } catch (e) {
      console.warn('Capa de circuitos:', e);
      DATA.circ = {};
    }
    return DATA.circ;
  }

  /* ── turnos: un Set de circuitos por turno (0 Matutino, 1 Vespertino, 2 Nocturno) ── */
  async function cargarTurnos(sb) {
    const { data, error } = await sb.from('zona_limpia_semaforo_planilla').select('filas').eq('id', 1).maybeSingle();
    if (error) throw error;
    if (!data) throw new Error('sin permiso para leer la planilla del Semáforo');
    const por = [new Set(), new Set(), new Set()];
    for (const f of Array.isArray(data.filas) ? data.filas : []) {
      const c = String(f?.circuito || '').trim().toUpperCase();
      if (c && por[f.turno]) por[f.turno].add(c);
    }
    DATA.porTurno = por;
    return por;
  }

  /* ── zonas: [{ nombre, coords: [[lat, lng], …] }] de las tareas de tipo ZONAS del mapa de tareas ── */
  async function cargarZonas() {
    const res = await fetch(URL_TAREAS, { cache: 'no-cache' });
    if (!res.ok) throw new Error('HTTP ' + res.status);
    const html = await res.text();
    const i = html.indexOf('const TASKS = ');
    if (i < 0) throw new Error('el mapa de tareas no trae TASKS');
    const linea = html.slice(i + 'const TASKS = '.length, html.indexOf('\n', i));   // TASKS va en una sola línea (build.py)
    const tareas = JSON.parse(linea.trim().replace(/;$/, ''));
    const vistas = new Set(), zonas = [];
    // Solo las tareas de tipo ZONAS (03/12, a pedido): las de tipo BARRIOS también traen contornos y no van en esta capa
    for (const t of tareas) if (String(t.tipo || '').trim().toUpperCase() === 'ZONAS') for (const z of t.zonas || []) {
      const nombre = String(z.name || t.tarea || '').trim(), coords = (z.coords || []).filter(p => Array.isArray(p) && p.length === 2);
      const k = nombre + '|' + coords.length + '|' + (coords[0] || '');
      if (coords.length < 3 || vistas.has(k)) continue;
      vistas.add(k);
      zonas.push({ nombre, coords });
    }
    DATA.zonas = zonas;
    return zonas;
  }

  window.CapaCircuitos = { TURNOS, COLOR_TURNO, COLOR_ZONAS, DATA, cargarCircuitos, cargarTurnos, cargarZonas };
})();
