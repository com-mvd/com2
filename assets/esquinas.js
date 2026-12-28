/* Ubica direcciones escritas a mano ("Calle de X a Y", "Calle y Calle") sin servicios de afuera (28/12/2026).
   - Calles y esquinas: assets/esquinas-montevideo.json, sacado de OpenStreetMap (ODbL) con
     Desktop/IA/tareas-especiales-com2/esquinas/armar_esquinas.py.
   - Municipio y circuito: capa de circuitos de Supabase (assets/capa-circuitos.js, la misma de Reclamos y Mapa COM).
   Uso: Esquinas.cargar() al abrir la página; await Esquinas.ubicar(texto) → null si no la reconoce, o
   { inicio, fin, municipio, circuito }: links de Google Maps con el punto exacto (fin '' en una esquina). El municipio y
   el circuito vienen '' si el lugar cae en el límite entre dos. */
(function () {
  'use strict';
  const URL_DATOS = 'assets/esquinas-montevideo.json?v=20261228';
  const ABREV = { av:'avenida', avda:'avenida', bv:'bulevar', br:'bulevar', bvar:'bulevar', blvr:'bulevar', blvar:'bulevar', boulevard:'bulevar',
    gral:'general', pte:'presidente', dr:'doctor', dra:'doctora', cno:'camino', cmno:'camino', cnel:'coronel', cap:'capitan',
    tte:'teniente', ing:'ingeniero', arq:'arquitecto', prof:'profesor', fco:'francisco', sta:'santa', sto:'santo', rbla:'rambla', psje:'pasaje',
    pje:'pasaje', hnos:'hermanos', rep:'republica', ma:'maria', alte:'almirante', cdte:'comandante' };
  // Palabras que suelen faltar o sobrar: ayudan a elegir pero no se exigen
  const DEBILES = new Set(['avenida','bulevar','calle','camino','general','doctor','doctora','presidente','coronel','capitan','teniente','ingeniero',
    'arquitecto','profesor','pasaje','almirante','comandante','brigadier','de','del','la','las','los','el','y','e']);
  const normal = t => String(t ?? '').toLowerCase().normalize('NFD').replace(/\p{Diacritic}/gu, '');
  const palabras = t => (normal(t).match(/[a-z0-9]+/g) || []).map(p => ABREV[p] || p);

  let calles = [], esquinas = {}, promesa = null;
  const guardadas = new Map();

  // Errores de tipeo: distancia de edición con corte (cambio, falta, sobra o dos letras cruzadas)
  function parecidas(a, b, max) {
    if (Math.abs(a.length - b.length) > max) return false;
    let antes = null, prev = Array.from({ length:b.length + 1 }, (_, i) => i);
    for (let i = 1; i <= a.length; i++) {
      const fila = [i];
      for (let j = 1; j <= b.length; j++) {
        const c = a[i - 1] === b[j - 1] ? 0 : 1;
        fila[j] = Math.min(prev[j] + 1, fila[j - 1] + 1, prev[j - 1] + c);
        if (i > 1 && j > 1 && a[i - 1] === b[j - 2] && a[i - 2] === b[j - 1]) fila[j] = Math.min(fila[j], antes[j - 2] + 1);
      }
      antes = prev; prev = fila;
    }
    return prev[b.length] <= max;
  }
  function puntosPalabra(q, c) {
    if (q === c) return 1;
    if (c.startsWith(q) && !/\d/.test(q)) return q.length >= 4 ? .85 : .6;
    if (/\d/.test(q + c) || q.length < 5) return 0;
    return parecidas(q, c, q.length >= 8 ? 2 : 1) ? .75 : 0;
  }
  // Qué tan bien describe lo escrito a un nombre de calle: 0 a 1. Todas las palabras fuertes escritas tienen que estar
  function puntosNombre(escrito, nombre) {
    const fuertes = escrito.filter(p => !DEBILES.has(p));
    const usadas = new Set();
    let suma = 0;
    for (const q of (fuertes.length ? fuertes : escrito)) {
      let mejor = 0, cual = -1;
      nombre.forEach((c, i) => { if (!usadas.has(i)) { const p = puntosPalabra(q, c); if (p > mejor) { mejor = p; cual = i; } } });
      if (!mejor) return 0;
      usadas.add(cual);
      suma += mejor;
    }
    const sobran = nombre.filter((c, i) => !usadas.has(i) && !DEBILES.has(c)).length;
    const debiles = escrito.filter(p => DEBILES.has(p) && p.length > 3);
    const coinciden = debiles.filter(p => nombre.includes(p)).length;
    return suma / (fuertes.length || escrito.length) - Math.min(.3, sobran * .08) + (debiles.length ? .04 * coinciden / debiles.length : 0);
  }
  function buscarCalle(texto) {
    const escrito = palabras(texto), clave = escrito.join(' ');
    if (!clave) return [];
    if (!guardadas.has(clave)) {
      const lista = [];
      calles.forEach((nombres, i) => {
        const p = Math.max(...nombres.map(nombre => puntosNombre(escrito, nombre)));
        if (p > .4) lista.push([i, p]);
      });
      guardadas.set(clave, lista.sort((a, b) => b[1] - a[1]).slice(0, 40));
    }
    return guardadas.get(clave);
  }

  const metros = (a, b) => Math.hypot((a[0] - b[0]) * 111195, (a[1] - b[1]) * 111195 * .8206);
  function cruce(i, j) {
    const v = esquinas[i < j ? i + '-' + j : j + '-' + i];
    return v ? Array.from({ length:v.length / 2 }, (_, k) => [v[k * 2] / 1e5, v[k * 2 + 1] / 1e5]) : null;
  }
  // Las dos (o tres) calles se eligen juntas: solo valen combinaciones que de verdad se cruzan
  function esquina(a, b) {
    const res = [];
    for (const [i, p] of buscarCalle(a)) for (const [j, q] of buscarCalle(b)) {
      const puntos = i !== j && cruce(i, j);
      if (puntos) res.push({ puntos:(p + q) / 2, a:puntos[0] });
    }
    return res;
  }
  function tramo(calle, x, y) {
    const res = [], bx = buscarCalle(x), by = buscarCalle(y);
    for (const [i, p] of buscarCalle(calle)) {
      const cx = bx.map(([j, q]) => [q, i !== j && cruce(i, j)]).filter(c => c[1]);
      const cy = by.map(([j, q]) => [q, i !== j && cruce(i, j)]).filter(c => c[1]);
      for (const [q, us] of cx) for (const [r, vs] of cy) {
        let mejor = null;
        for (const u of us) for (const v of vs) { const d = metros(u, v); if (d > 15 && (!mejor || d < mejor.d)) mejor = { a:u, b:v, d }; }
        if (mejor && mejor.d < 9000) res.push({ puntos:(p + q + r) / 3, a:mejor.a, b:mejor.b });
      }
    }
    return res;
  }
  function interpretar(direccion) {
    const texto = String(direccion || '').replace(/\([^)]*\)/g, ' ').replace(/\s[–—-]\s.*$/, ' ').replace(/[.;,\s]+$/, '').trim();
    const p = texto.split(/\s+/), n = p.map(normal), res = [];
    const une = (i, j) => p.slice(i, j).join(' ');
    const tramos = (abre, corta) => {
      for (let i = 1; i < p.length - 1; i++) if (abre.includes(n[i])) {
        for (let j = i + 2; j < p.length - 1; j++) {
          if (corta.includes(n[j])) res.push(...tramo(une(0, i), une(i + 1, j), une(j + 1, p.length)));
        }
      }
    };
    tramos(['de','del','desde'], ['a','al','hasta','hatsa']);
    if (!res.length) tramos(['entre'], ['y','e']);
    if (!res.length) for (let i = 1; i < p.length - 1; i++) {
      if (['y','e','esq','esq.','esquina'].includes(n[i])) res.push(...esquina(une(0, i), une(i + 1, p.length)));
    }
    if (!res.length) tramos(['de','del','desde'], ['y','e']);   // "Calle de X y Z"
    res.sort((a, b) => b.puntos - a.puntos);
    const [mejor] = res;
    if (!mejor || mejor.puntos < .62) return null;
    // Dos lugares distintos igual de buenos: no se adivina
    if (res.some(r => r !== mejor && mejor.puntos - r.puntos < .015 && metros(r.a, mejor.a) > 300)) return null;
    return mejor;
  }

  function enPoligono(lat, lng, poligonos) {
    return poligonos.some(anillos => anillos.reduce((dentro, anillo) => {
      for (let i = 0, j = anillo.length - 1; i < anillo.length; j = i++) {
        const [xi, yi] = anillo[i], [xj, yj] = anillo[j];
        if ((yi > lat) !== (yj > lat) && lng < (xj - xi) * (lat - yi) / (yj - yi) + xi) dentro = !dentro;
      }
      return dentro;
    }, false));
  }
  // Se mira el lugar y 25 m alrededor: si aparece más de un circuito, está en el límite y queda para elegir a mano.
  // Hay zonas sin circuito: ahí solo se completa el municipio, si todo lo que hay más cerca (hasta 800 m) es del mismo
  function zona({ a, b }) {
    const circ = window.CapaCircuitos?.DATA.circ || {};
    const centros = b ? [.25, .5, .75].map(t => [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t]) : [a];
    for (const radio of [25, 150, 400, 800]) {
      const vistos = new Set();
      for (const [lat, lng] of centros) for (let k = 0; k < 9; k++) {
        const r = k ? radio : 0, y = lat + r * Math.sin(k * Math.PI / 4) / 111195, x = lng + r * Math.cos(k * Math.PI / 4) / 91240;
        for (const c in circ) if (enPoligono(y, x, circ[c].g)) vistos.add(c);
      }
      if (!vistos.size) continue;
      const municipios = new Set([...vistos].map(c => circ[c].m));
      return { circuito:radio === 25 && vistos.size === 1 ? [...vistos][0] : '', municipio:municipios.size === 1 ? [...municipios][0] : '' };
    }
    return { circuito:'', municipio:'' };
  }

  function conCapa() {
    if (window.CapaCircuitos) return Promise.resolve();
    return new Promise((bien, mal) => {
      const s = document.createElement('script');
      s.src = 'assets/capa-circuitos.js?v=20261228';
      s.onload = bien; s.onerror = mal;
      document.head.append(s);
    });
  }
  function cargar() {
    promesa ??= (async () => {
      const capa = conCapa().then(() => window.CapaCircuitos.cargarCircuitos()).catch(() => {});
      const r = await fetch(URL_DATOS);
      if (!r.ok) throw new Error('HTTP ' + r.status);
      const datos = await r.json();
      calles = datos.calles.map(nombres => nombres.map(palabras));
      esquinas = datos.esquinas;
      await capa;
    })().catch(e => { promesa = null; throw e; });
    return promesa;
  }
  const link = p => 'https://www.google.com/maps/search/?api=1&query=' + encodeURIComponent(p[0].toFixed(6) + ',' + p[1].toFixed(6));
  async function ubicar(direccion) {
    await cargar();
    const lugar = interpretar(direccion);
    if (lugar) return { inicio:link(lugar.a), fin:lugar.b ? link(lugar.b) : '', ...zona(lugar) };
    // Listas pegadas del tipo "3. Circuito C111 (Municipio C)": sin calles, pero dicen el circuito
    const c = String(direccion || '').match(/\bcircuito\s+([a-g]h?_?\d{2,3})\b/i)?.[1].toUpperCase().replace('_', '');
    const datos = c && window.CapaCircuitos?.DATA.circ[c];
    return datos ? { inicio:'', fin:'', municipio:datos.m, circuito:c } : null;
  }
  window.Esquinas = { cargar, ubicar };
})();
