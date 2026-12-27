import './style.css';
import { Engine } from './gpu/engine';
import { GLEngine } from './gl/glengine';
import { type BaseEngine, type Extra, type Source } from './backend';
import { setupInstall } from './install';
import { CLIP, exportClip, motionExtra, videoType } from './motion';
import { CRT_SLIDERS, EFFECTS, FAMILIES, defaultsFor, geometry, type EffectDef, type Params } from './effects';

const $ = <T extends HTMLElement>(id: string) => document.getElementById(id) as T;
const status = $('status');
const canvas = $<HTMLCanvasElement>('view');
const drop = $('drop');
const hero = $<HTMLImageElement>('hero');
const table = $('table');
const compareBtn = $<HTMLButtonElement>('compare');
const splitInput = $<HTMLInputElement>('split');
const zoomBtn = $<HTMLButtonElement>('zoom');
const exportBtn = $<HTMLButtonElement>('export');
const progress = $('progress');
const bar = $('bar');
const formatSel = $<HTMLSelectElement>('format');
const qualityInput = $<HTMLInputElement>('quality');
const qualityField = $('qualityField');
const dateRow = $('dateRow');
const dateInput = $<HTMLInputElement>('date');
const showDate = $<HTMLInputElement>('showDate');
const borderRow = $('borderRow');
const vhsRow = $('vhsRow');
const osdSel = $<HTMLSelectElement>('osd');
const ratioBox = $<HTMLInputElement>('ratio43');
const borderBox = $<HTMLInputElement>('border');
const borderLabel = $('borderText');
const crtBox = $<HTMLInputElement>('crt');
const crtLabel = $('crtLabel');
const motionRow = $('motionRow');
const animateBox = $<HTMLInputElement>('animate');
const clipVideoBtn = $<HTMLButtonElement>('clipVideo');
const clipGifBtn = $<HTMLButtonElement>('clipGif');
// Vista en movimiento (solo efectos de video): tiempo de inicio de la animación.
let animT0 = 0;
let animTimer = 0;

// Cada efecto guarda sus propios ajustes.
const params: Record<number, Params> = Object.fromEntries(EFFECTS.map((fx) => [fx.id, defaultsFor(fx)]));
let current: EffectDef = EFFECTS[0];

const SORTED = FAMILIES.flatMap((f) => f.ids.map((id) => EFFECTS.find((fx) => fx.id === id)!));
const familyOf = (fx: EffectDef) => FAMILIES.find((f) => f.ids.includes(fx.id))!.name;
// Se parte con la instantánea.
current = EFFECTS.find((fx) => fx.id === 2)!;
/** Foto de ejemplo ya revelada con cada efecto: se ve antes de abrir una foto. */
const example = (fx: EffectDef, size: 'chica' | 'grande') => `./ejemplos/${fx.id}-${size}.webp`;
const extra: Extra = { seed: 1, split: 0, date: [1998, 1, 1] };

let engine: BaseEngine | null = null;
let viewCtx: unknown = null;
let fullBitmap: ImageBitmap | null = null;
let fileName = 'foto';
let previewTex: Source | null = null;
let previewScale = 1;
// Vista liviana mientras se arrastra un control: menos píxeles, y al soltar se redibuja completa.
let draftTex: Source | null = null;
let draftScale = 1;
let interactive = false;
const debug = new URLSearchParams(location.search).has('debug');
const debugBox = $('debug');
let thumbTex: Source | null = null;
let thumbScale = 1;
const thumbCtx: unknown[] = [];
const thumbImg: HTMLImageElement[] = [];
let thumbRun = 0;
const thumbCanvas: HTMLCanvasElement[] = [];
let loupeTex: Source | null = null;
let loupe: { src: [number, number]; out: [number, number] } | null = null;
let busy = false;
let frameRequested = false;

function setStatus(text: string, kind: 'ok' | 'warn' | 'error' = 'ok') {
  status.textContent = text;
  status.dataset.kind = kind;
}

/** Fecha por defecto: el día de hoy, pero en 1998. */
function initDate() {
  const now = new Date();
  const mm = String(now.getMonth() + 1).padStart(2, '0');
  const dd = String(now.getDate()).padStart(2, '0');
  dateInput.value = `1998-${mm}-${dd}`;
  syncDate();
}

function syncDate() {
  const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(dateInput.value);
  if (m) extra.date = [Number(m[1]), Number(m[2]), Number(m[3])];
}

function buildGallery() {
  const box = $('gallery');
  const tabs = $('tabs');
  const cards: HTMLElement[] = [];
  SORTED.forEach((fx, i) => {
    const card = document.createElement('button');
    card.type = 'button';
    card.className = 'card';
    card.classList.toggle('first', !SORTED[i - 1] || familyOf(fx) !== familyOf(SORTED[i - 1]));
    card.dataset.id = String(fx.id);
    card.dataset.family = familyOf(fx);
    card.style.setProperty('--i', String(i));
    card.setAttribute('aria-pressed', String(fx === current));
    const thumb = document.createElement('div');
    thumb.className = 'thumb';
    const c = document.createElement('canvas');
    c.hidden = true;
    const img = document.createElement('img');
    img.src = example(fx, 'chica');
    img.alt = '';
    thumb.append(c, img);
    const name = document.createElement('span');
    name.textContent = fx.name;
    card.append(thumb, name);
    card.addEventListener('click', () => selectEffect(fx));
    box.append(card);
    cards.push(card);
    thumbCanvas[fx.id] = c;
    thumbImg[fx.id] = img;
  });
  // Flechas para pasar de un efecto a otro.
  box.addEventListener('keydown', (e) => {
    const step = e.key === 'ArrowRight' ? 1 : e.key === 'ArrowLeft' ? -1 : 0;
    const visible = cards.filter((c) => !c.hidden);
    const at = visible.indexOf(document.activeElement as HTMLElement);
    if (!step || at < 0) return;
    e.preventDefault();
    const next = visible[Math.min(visible.length - 1, Math.max(0, at + step))];
    next.focus();
    next.click();
  });
  // La rueda del mouse recorre la hoja a lo ancho.
  box.addEventListener('wheel', (e) => {
    if (Math.abs(e.deltaY) <= Math.abs(e.deltaX) || box.scrollWidth <= box.clientWidth) return;
    e.preventDefault();
    box.scrollLeft += e.deltaY;
  }, { passive: false });

  for (const family of ['Todos', ...FAMILIES.map((f) => f.name)]) {
    const tab = document.createElement('button');
    tab.type = 'button';
    tab.className = 'tab';
    tab.textContent = family;
    tab.setAttribute('aria-pressed', String(family === 'Todos'));
    tab.addEventListener('click', () => {
      for (const t of tabs.children) t.setAttribute('aria-pressed', String(t === tab));
      let k = 0;
      for (const c of cards) {
        c.hidden = family !== 'Todos' && c.dataset.family !== family;
        if (!c.hidden) c.style.setProperty('--i', String(k++));
      }
      box.scrollLeft = 0;
    });
    tabs.append(tab);
  }
  markCurrent(false);
}

const NS = 'http://www.w3.org/2000/svg';
const loop = document.createElementNS(NS, 'svg');
loop.setAttribute('class', 'loop');
loop.setAttribute('viewBox', '0 0 132 98');
loop.setAttribute('preserveAspectRatio', 'none');
loop.setAttribute('aria-hidden', 'true');
const loopPath = document.createElementNS(NS, 'path');
loopPath.setAttribute('pathLength', '1');
loopPath.setAttribute('d', 'M20 13 C46 3 96 2 116 13 C131 23 129 70 117 84 C100 97 34 97 15 87 C2 78 3 27 13 16 C24 7 52 6 78 9');
loop.append(loopPath);

/** Encierra el efecto elegido con lápiz graso, como en una hoja de contacto. */
function markCurrent(draw = true) {
  for (const card of document.querySelectorAll<HTMLElement>('.card')) {
    const on = card.dataset.id === String(current.id);
    card.setAttribute('aria-pressed', String(on));
    if (!on) continue;
    loop.classList.remove('draw');
    card.append(loop);
    if (!draw) continue;
    void loop.getBoundingClientRect();
    loop.classList.add('draw');
    card.scrollIntoView({ block: 'nearest', inline: 'nearest' });
  }
}

const borderName = (fx: EffectDef) => fx.printFrame ? 'Margen de papel blanco'
  : fx.super8 ? 'Borde de película Super 8'
  : fx.plate ? 'Placa de metal'
  : fx.deckle ? 'Copia dentada en hoja de álbum'
  : fx.glassMat ? 'Máscara de papel negro'
  : fx.scene ? 'Franjas negras'
  : 'Borde de película de 35 mm';

function buildControls() {
  const box = $('controls');
  box.innerHTML = '';
  const p = params[current.id];
  const sliders = current.tape && p.crt > 0.5 ? [...current.sliders, ...CRT_SLIDERS] : current.sliders;
  for (const s of sliders) {
    const wrap = document.createElement('label');
    wrap.className = 'slider';
    const head = document.createElement('div');
    head.className = 'slider-head';
    const name = document.createElement('span');
    name.textContent = s.label;
    const val = document.createElement('span');
    val.className = 'slider-val';
    head.append(name, val);
    const input = document.createElement('input');
    input.type = 'range';
    input.min = String(s.min);
    input.max = String(s.max);
    input.step = String(s.step);
    input.value = String(p[s.key]);
    const fmt = s.format ?? ((v: number) => v.toFixed(2));
    const def = defaultsFor(current)[s.key];
    input.style.setProperty('--def', String((def - s.min) / (s.max - s.min)));
    const sync = () => {
      p[s.key] = Number(input.value);
      val.textContent = fmt(p[s.key]);
      // El formato y el encuadre de cine cambian el tamaño de la salida.
      if (s.key === 'ratio' || s.key === 'framePos') {
        if (loupe) closeLoupe();
        else refit();
      }
      requestFrame();
    };
    input.addEventListener('input', sync);
    input.addEventListener('dblclick', () => { input.value = String(def); sync(); });
    input.addEventListener('change', () => drawThumb(current));
    val.textContent = fmt(p[s.key]);
    wrap.append(head, input);
    box.append(wrap);
  }
  dateRow.hidden = !current.hasDate;
  showDate.checked = p.showDate > 0.5;
  borderRow.hidden = !current.canBorder && !current.printFrame;
  borderBox.checked = p.border > 0.5;
  borderLabel.textContent = borderName(current);
  vhsRow.hidden = current.aux !== 'vhs';
  motionRow.hidden = current.aux !== 'vhs';
  // La tele de tubo no tiene texto de cinta ni opción de verse en otra tele.
  osdSel.hidden = !current.tape;
  crtLabel.hidden = !current.tape;
  crtBox.checked = p.crt > 0.5;
  osdSel.value = String(Math.round(p.osd));
  ratioBox.checked = p.ratio43 > 0.5;
  $('effectName').textContent = current.name;
  $('effectDesc').textContent = current.description;
}

/** Nombre y descripción del efecto junto a la foto de ejemplo. */
function showCaption() {
  $('captionName').textContent = current.name;
  $('captionDesc').textContent = current.description;
}

function selectEffect(fx: EffectDef) {
  if (busy) return;
  current = fx;
  markCurrent();
  hero.classList.remove('developing');
  hero.src = example(fx, 'grande');
  showCaption();
  hero.alt = `Foto de ejemplo de un gato con el efecto ${fx.name}`;
  buildControls();
  if (loupe) closeLoupe();
  else refit();
  requestFrame();
}

function requestFrame() {
  if (frameRequested) return;
  frameRequested = true;
  requestAnimationFrame(() => {
    frameRequested = false;
    draw();
  });
}

/** Cambia la resolución del canvas sin cambiar su tamaño en pantalla. */
function setCanvasPixels(w: number, h: number) {
  if (canvas.width !== w) canvas.width = w;
  if (canvas.height !== h) canvas.height = h;
}

function animating() {
  return animateBox.checked && current.aux === 'vhs' && !busy;
}

function draw() {
  if (!engine || !viewCtx || !fullBitmap) return;
  const p = params[current.id];
  const t0 = performance.now();
  // En movimiento: ruido nuevo en cada cuadro y unos 20 cuadros por segundo en la vista.
  const moving = animating();
  const x = moving ? motionExtra(extra, (t0 - animT0) / 1000) : extra;
  clearTimeout(animTimer);
  if (moving) animTimer = window.setTimeout(requestFrame, 50);
  try {
    paint(p, x);
  } catch (e) {
    console.error(e);
    setStatus(`La tarjeta gráfica no pudo preparar ${current.name}: ${(e as Error).message}`, 'error');
    return;
  }
  if (debug) {
    engine.finish().then(() => {
      const ms = performance.now() - t0;
      debugBox.hidden = false;
      debugBox.textContent = `${engine!.kind} · ${engine!.renderer} · ${ms.toFixed(1)} ms por cuadro · ${canvas.width}×${canvas.height}${interactive ? ' (arrastrando)' : ''}`;
    });
  }
}

function paint(p: Params, x: Extra) {
  if (!engine || !viewCtx) return;
  if (loupe && loupeTex) {
    engine.render(viewCtx, current, p, x, loupeTex, 1, loupe.src, loupe.out);
  } else if (previewTex) {
    const [OW, OH] = engine.outputSize(current, p);
    const useDraft = interactive && draftTex !== null;
    const tex = useDraft ? draftTex! : previewTex;
    const sc = useDraft ? draftScale : previewScale;
    setCanvasPixels(Math.max(1, Math.round(OW * sc)), Math.max(1, Math.round(OH * sc)));
    engine.render(viewCtx, current, p, x, tex, sc);
  }
}

/**
 * Las miniaturas se dibujan de a una, dejando respirar a la página: en WebGL2 cada efecto
 * compila su programa la primera vez.
 */
function drawThumbs() {
  const run = ++thumbRun;
  const queue = [current, ...SORTED.filter((fx) => fx !== current)];
  const next = () => {
    if (run !== thumbRun || busy) return;
    const fx = queue.shift();
    if (!fx) return;
    drawThumb(fx);
    if ('requestIdleCallback' in window) requestIdleCallback(next, { timeout: 200 });
    else setTimeout(next, 16);
  };
  next();
}

function drawThumb(fx: EffectDef) {
  if (!engine || !thumbTex || !fullBitmap) return;
  const c = thumbCanvas[fx.id];
  const g = geometry(fx, fullBitmap.width, fullBitmap.height, params[fx.id]);
  c.width = Math.max(1, Math.round(g.outW * thumbScale));
  c.height = Math.max(1, Math.round(g.outH * thumbScale));
  thumbCtx[fx.id] ??= engine.attach(c);
  if (!thumbCtx[fx.id]) return;
  try {
    engine.render(thumbCtx[fx.id], fx, params[fx.id], { ...extra, split: 0 }, thumbTex, thumbScale);
  } catch (e) {
    console.error(fx.name, e);
    return;
  }
  c.hidden = false;
  thumbImg[fx.id].hidden = true;
}

/** Espacio libre para la foto, en puntos de pantalla. */
function room(): { width: number; height: number } {
  return { width: Math.max(120, table.clientWidth), height: Math.max(120, table.clientHeight) };
}

/**
 * Ajusta la vista al efecto actual. Los que recortan (cine, cuadrados) usan otra parte de la
 * mesa: si la escala que conviene cambia, se rehace la vista previa para que no pierda nitidez.
 */
function refit() {
  if (!engine || !fullBitmap) return;
  sizeCanvasToPreview();
  if (Math.abs(previewFit() / previewScale - 1) > 0.04) buildPreview();
}

/** Escala de la vista previa: el espacio disponible en píxeles reales de pantalla. */
function previewFit(): number {
  const [W, H] = engine!.fullSize;
  const [OW, OH] = engine!.outputSize(current, params[current.id]);
  const stage = room();
  const dpr = Math.min(window.devicePixelRatio || 1, 2);
  const maxW = Math.max(200, stage.width * dpr);
  const maxH = Math.max(200, stage.height * dpr);
  // En modo software se limita más, porque cada píxel cuesta mucho.
  const cap = engine!.software ? 1280 : 2048;
  return Math.min(1, maxW / OW, maxH / OH, cap / Math.max(W, H));
}

function sizeCanvasToPreview() {
  if (!engine || !fullBitmap) return;
  const [OW, OH] = engine.outputSize(current, params[current.id]);
  const stage = room();
  const dpr = Math.min(window.devicePixelRatio || 1, 2);
  const fitScale = Math.min(1, (stage.width * dpr) / (OW * previewScale), (stage.height * dpr) / (OH * previewScale));
  canvas.width = Math.max(1, Math.round(OW * previewScale));
  canvas.height = Math.max(1, Math.round(OH * previewScale));
  canvas.style.width = `${(canvas.width * Math.min(1, fitScale)) / dpr}px`;
  canvas.style.height = `${(canvas.height * Math.min(1, fitScale)) / dpr}px`;
}

let previewRun = 0;
async function buildPreview() {
  if (!engine || !fullBitmap) return;
  const run = ++previewRun;
  const photo = fullBitmap;
  const s0 = previewFit();
  const pw = Math.max(1, Math.round(photo.width * s0));
  const ph = Math.max(1, Math.round(photo.height * s0));
  // Copia más chica para dibujar mientras se arrastran los controles.
  const f = engine.software ? 0.35 : 0.5;
  const dw = Math.max(1, Math.round(pw * f)), dh = Math.max(1, Math.round(ph * f));
  let bmps: ImageBitmap[];
  try {
    bmps = await Promise.all([
      createImageBitmap(photo, { resizeWidth: pw, resizeHeight: ph, resizeQuality: 'high' }),
      createImageBitmap(photo, { resizeWidth: dw, resizeHeight: dh, resizeQuality: 'medium' }),
    ]);
  } catch (e) {
    if (photo !== fullBitmap) return; // la foto se quitó mientras tanto
    throw e;
  }
  // Si entretanto se pidió otra vista o se cambió la foto, esta ya no sirve.
  if (run !== previewRun || photo !== fullBitmap) {
    bmps.forEach((b) => b.close());
    return;
  }
  if (previewTex) engine.freeSource(previewTex);
  if (draftTex) engine.freeSource(draftTex);
  previewTex = engine.makeSource(bmps[0]);
  previewScale = pw / photo.width;
  draftTex = engine.makeSource(bmps[1]);
  draftScale = dw / photo.width;
  bmps.forEach((b) => b.close());
  if (!loupe) sizeCanvasToPreview();
  requestFrame();
}

async function buildThumbs() {
  if (!engine || !fullBitmap) return;
  const dpr = Math.min(window.devicePixelRatio || 1, 2);
  const long = Math.round(112 * dpr);
  const s = Math.min(1, long / Math.max(fullBitmap.width, fullBitmap.height));
  const tw = Math.max(1, Math.round(fullBitmap.width * s));
  const th = Math.max(1, Math.round(fullBitmap.height * s));
  const bmp = await createImageBitmap(fullBitmap, { resizeWidth: tw, resizeHeight: th, resizeQuality: 'high' });
  if (thumbTex) engine.freeSource(thumbTex);
  thumbTex = engine.makeSource(bmp);
  thumbScale = tw / fullBitmap.width;
  bmp.close();
  drawThumbs();
}

async function loadFile(file: File) {
  if (!engine || busy) return;
  if (!file.type.startsWith('image/')) {
    setStatus('Ese archivo no es una imagen.', 'warn');
    return;
  }
  setStatus('Leyendo la foto…');
  let bmp: ImageBitmap;
  try {
    bmp = await createImageBitmap(file, { imageOrientation: 'from-image', premultiplyAlpha: 'none', colorSpaceConversion: 'default' });
  } catch {
    setStatus('El navegador no pudo leer esta foto. Prueba con JPEG o PNG (HEIC solo se lee en Safari).', 'error');
    return;
  }
  fullBitmap?.close();
  fullBitmap = bmp;
  fileName = file.name.replace(/\.[^.]+$/, '') || 'foto';
  loupe = null;
  if (loupeTex) engine.freeSource(loupeTex);
  loupeTex = null;
  canvas.classList.remove('loupe');
  await engine.setImage(bmp);
  drop.hidden = true;
  document.body.dataset.foto = 'si';
  canvas.hidden = false;
  zoomBtn.setAttribute('aria-pressed', 'false');
  exportBtn.disabled = false;
  await buildPreview();
  await buildThumbs();
  if (engine.software) setStatus('Listo, pero el navegador dibuja sin la tarjeta gráfica y va lento. Activa la aceleración por hardware en su configuración.', 'warn');
  else setStatus(`${bmp.width} × ${bmp.height} px. Elige un efecto en la hoja de contacto.`);
}

/** Quita la foto actual y vuelve a la pantalla de inicio, sin recargar el sitio. */
function clearImage() {
  if (!engine || busy || !fullBitmap) return;
  loupe = null;
  canvas.classList.remove('loupe');
  for (const t of [previewTex, draftTex, thumbTex, loupeTex]) if (t) engine.freeSource(t);
  previewTex = draftTex = thumbTex = loupeTex = null;
  engine.clearImage();
  fullBitmap.close();
  fullBitmap = null;
  canvas.hidden = true;
  thumbRun++;
  setCompare(false);
  zoomBtn.setAttribute('aria-pressed', 'false');
  document.body.dataset.foto = 'no';
  drop.hidden = false;
  exportBtn.disabled = true;
  for (const fx of EFFECTS) {
    thumbCanvas[fx.id].hidden = true;
    thumbImg[fx.id].hidden = false;
  }
  setStatus('Foto quitada. Elige otra cuando quieras.');
}

function closeLoupe() {
  loupe = null;
  if (loupeTex) engine?.freeSource(loupeTex);
  loupeTex = null;
  canvas.classList.remove('loupe');
  zoomBtn.setAttribute('aria-pressed', 'false');
  setStatus('');
  refit();
  requestFrame();
}

/** Línea de antes y después: se arrastra sobre la foto o con el control de abajo. */
function setCompare(on: boolean) {
  compareBtn.setAttribute('aria-pressed', String(on));
  splitInput.hidden = !on;
  canvas.classList.toggle('comparing', on);
  extra.split = on ? Number(splitInput.value) : 0;
  requestFrame();
}

async function toggleLoupe(ev?: MouseEvent) {
  if (!engine || !fullBitmap || busy) return;
  if (loupe) {
    closeLoupe();
    return;
  }
  const [OW, OH] = engine.outputSize(current, params[current.id]);
  const rect = canvas.getBoundingClientRect();
  // Sin clic (desde el botón) se mira el centro.
  const fx = ev ? (ev.clientX - rect.left) / rect.width : 0.5;
  const fy = ev ? (ev.clientY - rect.top) / rect.height : 0.5;
  const stage = room();
  const dpr = Math.min(window.devicePixelRatio || 1, 2);
  const w = Math.min(OW, Math.round(stage.width * dpr), 2048);
  const h = Math.min(OH, Math.round(stage.height * dpr), 2048);
  const ox = Math.round(Math.min(Math.max(fx * OW - w / 2, 0), OW - w));
  const oy = Math.round(Math.min(Math.max(fy * OH - h / 2, 0), OH - h));
  const [sx, sy, sw, sh] = engine.sourceRegion(current, params[current.id], ox, oy, w, h);
  const crop = await createImageBitmap(fullBitmap, sx, sy, sw, sh);
  if (loupeTex) engine.freeSource(loupeTex);
  loupeTex = engine.makeSource(crop);
  crop.close();
  loupe = { src: [sx, sy], out: [ox, oy] };
  canvas.width = w;
  canvas.height = h;
  canvas.style.width = `${w / dpr}px`;
  canvas.style.height = `${h / dpr}px`;
  canvas.classList.add('loupe');
  zoomBtn.setAttribute('aria-pressed', 'true');
  setStatus('Vista al 100 %, igual a la exportación. Haz clic para volver.');
  requestFrame();
}

async function doExport() {
  if (!engine || busy) return;
  busy = true;
  exportBtn.disabled = true;
  progress.hidden = false;
  bar.style.width = '0%';
  const type = formatSel.value;
  const q = Math.min(100, Math.max(50, Number(qualityInput.value) || 94)) / 100;
  const t0 = performance.now();
  setStatus('Exportando a tamaño completo…');
  try {
    const blob = await engine.export(current, params[current.id], extra, type, q, (f) => { bar.style.width = `${Math.round(f * 100)}%`; });
    const ext = type === 'image/png' ? 'png' : type === 'image/webp' ? 'webp' : 'jpg';
    const slug = current.name.toLowerCase().normalize('NFD').replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '');
    const a = document.createElement('a');
    a.href = URL.createObjectURL(blob);
    a.download = `${fileName}-${slug}.${ext}`;
    a.click();
    setTimeout(() => URL.revokeObjectURL(a.href), 10_000);
    const secs = ((performance.now() - t0) / 1000).toFixed(1);
    setStatus(`Exportada en ${secs} s (${(blob.size / 1e6).toFixed(1)} MB).`);
  } catch (e) {
    console.error(e);
    setStatus(`No se pudo exportar: ${(e as Error).message}`, 'error');
  } finally {
    busy = false;
    exportBtn.disabled = false;
    setTimeout(() => { progress.hidden = true; }, 600);
    requestFrame();
  }
}

async function doClip(kind: 'video' | 'gif') {
  if (!engine || busy || !fullBitmap) return;
  busy = true;
  exportBtn.disabled = clipVideoBtn.disabled = clipGifBtn.disabled = true;
  progress.hidden = false;
  bar.style.width = '0%';
  const cfg = CLIP[kind];
  setStatus(kind === 'video'
    ? `Grabando ${cfg.seconds} s de video en tiempo real…`
    : `Preparando un GIF de ${cfg.seconds} s…`);
  try {
    const { blob, ext } = await exportClip(engine, current, params[current.id], extra, fullBitmap, kind,
      (f) => { bar.style.width = `${Math.round(f * 100)}%`; });
    const slug = current.name.toLowerCase().normalize('NFD').replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '');
    const a = document.createElement('a');
    a.href = URL.createObjectURL(blob);
    a.download = `${fileName}-${slug}.${ext}`;
    a.click();
    setTimeout(() => URL.revokeObjectURL(a.href), 10_000);
    setStatus(`Listo: ${ext.toUpperCase()} de ${(blob.size / 1e6).toFixed(1)} MB.`);
  } catch (e) {
    console.error(e);
    setStatus(`No se pudo exportar: ${(e as Error).message}`, 'error');
  } finally {
    busy = false;
    exportBtn.disabled = clipGifBtn.disabled = false;
    clipVideoBtn.disabled = !videoType();
    setTimeout(() => { progress.hidden = true; }, 600);
    requestFrame();
  }
}

async function init() {
  hero.src = example(current, 'grande');
  hero.classList.add('developing');
  showCaption();
  setupInstall((t) => setStatus(t));
  initDate();
  buildGallery();
  buildControls();
  // WebGPU primero; si el navegador no lo entrega, el respaldo WebGL2.
  // Con ?motor=webgl en la dirección se fuerza el respaldo (sirve para comparar).
  const forceGL = new URLSearchParams(location.search).get('motor') === 'webgl';
  let gpuProblem = '';
  let res: BaseEngine | string = forceGL ? 'forzado' : await Engine.create();
  if (typeof res === 'string') {
    gpuProblem = res;
    res = GLEngine.create(canvas);
  } else if (res.software) {
    // WebGPU solo por software es lento: si WebGL2 usa la tarjeta gráfica, es mejor.
    const gl = GLEngine.create(canvas);
    if (typeof gl !== 'string') res = gl;
  }
  if (new URLSearchParams(location.search).has('prueba')) res = new (await import('./prueba')).FakeEngine();
  if (typeof res === 'string') {
    console.warn(gpuProblem, res);
    setStatus('Este navegador no deja usar la tarjeta gráfica, y sin ella los efectos no funcionan. Activa la aceleración por hardware en su configuración o abre el sitio en otro navegador.', 'error');
    drop.classList.add('disabled');
    return;
  }
  engine = res;
  engine.onError((msg) => {
    console.error(msg);
    setStatus(`Error de la tarjeta gráfica: ${msg}. Recarga la página.`, 'error');
  });
  viewCtx = engine.attach(canvas);
  if (!viewCtx) {
    setStatus('No se pudo dibujar en la página con la tarjeta gráfica.', 'error');
    return;
  }
  if (engine.software && engine.kind === 'webgl2') {
    setStatus('El navegador está dibujando sin la tarjeta gráfica, por eso va lento. Activa la aceleración por hardware en la configuración del navegador (en Opera GX: Configuración > Navegador > Sistema) y reinícialo.', 'warn');
  } else if (engine.kind === 'webgl2') {
    setStatus(forceGL ? 'Usando WebGL2.' : '');
  } else if (engine.software) {
    setStatus('Este navegador no entrega la tarjeta gráfica: los efectos funcionan, pero más lento.', 'warn');
  } else {
    setStatus('');
  }

  // Se vacía el valor después de leerlo, para poder volver a elegir el mismo archivo.
  for (const id of ['file', 'file2']) {
    $<HTMLInputElement>(id).addEventListener('change', (e) => {
      const input = e.target as HTMLInputElement;
      const f = input.files?.[0];
      input.value = '';
      if (f) loadFile(f);
    });
  }
  $('clearImg').addEventListener('click', clearImage);
  animateBox.addEventListener('change', () => { animT0 = performance.now(); requestFrame(); });
  clipVideoBtn.addEventListener('click', () => doClip('video'));
  clipGifBtn.addEventListener('click', () => doClip('gif'));
  if (!videoType()) {
    clipVideoBtn.disabled = true;
    clipVideoBtn.title = 'Este navegador no puede grabar video';
  }
  const stage = $('stage');
  stage.addEventListener('dragover', (e) => { e.preventDefault(); stage.classList.add('over'); });
  stage.addEventListener('dragleave', () => stage.classList.remove('over'));
  stage.addEventListener('drop', (e) => {
    e.preventDefault();
    stage.classList.remove('over');
    const f = e.dataTransfer?.files?.[0];
    if (f) loadFile(f);
  });
  $('sample').addEventListener('click', async () => {
    try {
      const res = await fetch('./ejemplos/gato.jpg');
      if (!res.ok) throw new Error(String(res.status));
      await loadFile(new File([await res.blob()], 'gato.jpg', { type: 'image/jpeg' }));
    } catch (e) {
      console.error(e);
      setStatus('No se pudo abrir la foto de ejemplo. Revisa tu conexión.', 'error');
    }
  });
  compareBtn.addEventListener('click', () => setCompare(compareBtn.getAttribute('aria-pressed') !== 'true'));
  splitInput.addEventListener('input', () => { extra.split = Number(splitInput.value); requestFrame(); });
  zoomBtn.addEventListener('click', () => toggleLoupe());
  const comparing = () => canvas.classList.contains('comparing');
  const dragSplit = (e: PointerEvent) => {
    const r = canvas.getBoundingClientRect();
    splitInput.value = String(Math.min(1, Math.max(0, (e.clientX - r.left) / r.width)));
    extra.split = Number(splitInput.value);
    requestFrame();
  };
  canvas.addEventListener('pointerdown', (e) => {
    if (!comparing()) return;
    canvas.setPointerCapture(e.pointerId);
    dragSplit(e);
  });
  canvas.addEventListener('pointermove', (e) => { if (canvas.hasPointerCapture(e.pointerId)) dragSplit(e); });
  canvas.addEventListener('click', (e) => { if (!comparing()) toggleLoupe(e); });
  // Mientras se arrastra un control se dibuja la vista liviana; al soltar, la completa.
  const panel = $('panel');
  panel.addEventListener('pointerdown', (e) => {
    if ((e.target as HTMLElement).matches('input[type="range"]')) interactive = true;
  });
  const endInteractive = () => {
    if (!interactive) return;
    interactive = false;
    requestFrame();
  };
  window.addEventListener('pointerup', endInteractive);
  window.addEventListener('pointercancel', endInteractive);
  panel.addEventListener('change', endInteractive);
  $('vary').addEventListener('click', () => {
    extra.seed = 1 + Math.floor(Math.random() * 9000);
    requestFrame();
  });
  $('reset').addEventListener('click', () => {
    params[current.id] = defaultsFor(current);
    buildControls();
    if (loupe) closeLoupe();
    else refit();
    requestFrame();
    drawThumb(current);
  });
  showDate.addEventListener('change', () => { params[current.id].showDate = showDate.checked ? 1 : 0; requestFrame(); });
  // Cambios de geometría (borde de película, 4:3): cambia el tamaño de salida.
  const geometryChanged = () => {
    if (loupe) closeLoupe();
    else refit();
    requestFrame();
    drawThumb(current);
  };
  borderBox.addEventListener('change', () => { params[current.id].border = borderBox.checked ? 1 : 0; geometryChanged(); });
  ratioBox.addEventListener('change', () => { params[current.id].ratio43 = ratioBox.checked ? 1 : 0; geometryChanged(); });
  crtBox.addEventListener('change', () => { params[current.id].crt = crtBox.checked ? 1 : 0; buildControls(); requestFrame(); drawThumbs(); });
  osdSel.addEventListener('change', () => { params[current.id].osd = Number(osdSel.value); requestFrame(); });
  dateInput.addEventListener('change', () => { syncDate(); requestFrame(); drawThumbs(); });
  exportBtn.addEventListener('click', doExport);
  formatSel.addEventListener('change', () => { qualityField.hidden = formatSel.value === 'image/png'; });
  let resizeTimer = 0;
  let lastW = 0, lastH = 0;
  new ResizeObserver(() => {
    // En el teléfono la barra del navegador cambia un poco el alto al deslizar: no hace falta rehacer nada.
    const r = room();
    if (r.width === lastW && Math.abs(r.height - lastH) < 60) return;
    clearTimeout(resizeTimer);
    resizeTimer = window.setTimeout(() => {
      lastW = r.width; lastH = r.height;
      if (fullBitmap && !loupe) buildPreview();
    }, 200);
  }).observe(table);
}

init();
