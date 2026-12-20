import './style.css';
import { Engine } from './gpu/engine';
import { GLEngine } from './gl/glengine';
import { type BaseEngine, type Extra, type Source } from './backend';
import { CLIP, exportClip, motionExtra, videoType } from './motion';
import { CRT_SLIDERS, EFFECTS, defaultsFor, geometry, type EffectDef, type Params } from './effects';

const $ = <T extends HTMLElement>(id: string) => document.getElementById(id) as T;
const status = $('status');
const canvas = $<HTMLCanvasElement>('view');
const drop = $('drop');
const hint = $('hint');
const imgbar = $('imgbar');
const exportBtn = $<HTMLButtonElement>('export');
const info = $('info');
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
  box.innerHTML = '';
  for (const fx of EFFECTS) {
    const card = document.createElement('button');
    card.type = 'button';
    card.className = 'card';
    card.dataset.id = String(fx.id);
    card.setAttribute('aria-pressed', String(fx === current));
    const thumb = document.createElement('div');
    thumb.className = 'thumb';
    const c = document.createElement('canvas');
    c.hidden = true;
    const empty = document.createElement('div');
    empty.className = 'empty';
    thumb.append(c, empty);
    const name = document.createElement('span');
    name.textContent = fx.name;
    card.append(thumb, name);
    card.addEventListener('click', () => selectEffect(fx));
    box.append(card);
    thumbCanvas[fx.id] = c;
  }
}

function buildControls() {
  const box = $('controls');
  box.innerHTML = '';
  const p = params[current.id];
  const sliders = current.id === 3 && p.crt > 0.5 ? [...current.sliders, ...CRT_SLIDERS] : current.sliders;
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
    const sync = () => {
      p[s.key] = Number(input.value);
      val.textContent = fmt(p[s.key]);
      requestFrame();
    };
    input.addEventListener('input', sync);
    input.addEventListener('dblclick', () => { input.value = String(defaultsFor(current)[s.key]); sync(); });
    val.textContent = fmt(p[s.key]);
    wrap.append(head, input);
    box.append(wrap);
  }
  // Comparación antes/después, común a todos los efectos.
  const wrap = document.createElement('label');
  wrap.className = 'slider';
  wrap.innerHTML = '<div class="slider-head"><span>Antes / después</span><span class="slider-val"></span></div>';
  const input = document.createElement('input');
  input.type = 'range'; input.min = '0'; input.max = '1'; input.step = '0.01'; input.value = String(extra.split);
  const val = wrap.querySelector('.slider-val') as HTMLElement;
  const sync = () => {
    extra.split = Number(input.value);
    val.textContent = extra.split === 0 ? 'apagado' : `${Math.round(extra.split * 100)} %`;
    requestFrame();
  };
  input.addEventListener('input', sync);
  sync();
  wrap.append(input);
  box.append(wrap);

  dateRow.hidden = !current.hasDate;
  showDate.checked = p.showDate > 0.5;
  borderRow.hidden = !current.canBorder && !current.printFrame;
  borderBox.checked = p.border > 0.5;
  borderLabel.textContent = current.printFrame ? 'Margen de papel blanco' : current.super8 ? 'Borde de película Super 8' : current.plate ? 'Placa de metal' : 'Borde de película de 35 mm';
  vhsRow.hidden = current.aux !== 'vhs';
  motionRow.hidden = current.aux !== 'vhs';
  // La tele de tubo no tiene texto de cinta ni opción de verse en otra tele.
  osdSel.hidden = current.id !== 3;
  crtLabel.hidden = current.id !== 3;
  crtBox.checked = p.crt > 0.5;
  osdSel.value = String(Math.round(p.osd));
  ratioBox.checked = p.ratio43 > 0.5;
  $('effectName').textContent = current.name;
  $('effectDesc').textContent = current.description;
}

function selectEffect(fx: EffectDef) {
  if (busy) return;
  current = fx;
  for (const card of document.querySelectorAll<HTMLElement>('.card')) {
    card.setAttribute('aria-pressed', String(card.dataset.id === String(fx.id)));
  }
  buildControls();
  if (loupe) closeLoupe();
  else sizeCanvasToPreview();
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
  if (debug) {
    engine.finish().then(() => {
      const ms = performance.now() - t0;
      debugBox.hidden = false;
      debugBox.textContent = `${engine!.kind} · ${engine!.renderer} · ${ms.toFixed(1)} ms por cuadro · ${canvas.width}×${canvas.height}${interactive ? ' (arrastrando)' : ''}`;
    });
  }
}

function drawThumbs() {
  if (!engine || !thumbTex || !fullBitmap) return;
  for (const fx of EFFECTS) {
    const c = thumbCanvas[fx.id];
    const g = geometry(fx, fullBitmap.width, fullBitmap.height, params[fx.id]);
    c.width = Math.max(1, Math.round(g.outW * thumbScale));
    c.height = Math.max(1, Math.round(g.outH * thumbScale));
    c.hidden = false;
    (c.nextElementSibling as HTMLElement | null)?.remove();
    if (!thumbCtx[fx.id]) {
      const ctx = engine.attach(c);
      if (!ctx) continue;
      thumbCtx[fx.id] = ctx;
    }
    engine.render(thumbCtx[fx.id], fx, params[fx.id], { ...extra, split: 0 }, thumbTex, thumbScale);
  }
}

/** Escala de la vista previa: el espacio disponible en píxeles reales de pantalla. */
function previewFit(): number {
  const [W, H] = engine!.fullSize;
  const stage = $('stage').getBoundingClientRect();
  const dpr = Math.min(window.devicePixelRatio || 1, 2);
  const maxW = Math.max(200, (stage.width - 32) * dpr);
  const maxH = Math.max(200, (stage.height - 32) * dpr);
  // Se reserva espacio para el marco más alto (instantánea: 107/79 del lado corto).
  // En modo software se limita más, porque cada píxel cuesta mucho.
  const cap = engine!.software ? 1280 : 2048;
  return Math.min(1, maxW / W, maxH / (H * 1.1), cap / Math.max(W, H));
}

function sizeCanvasToPreview() {
  if (!engine || !fullBitmap) return;
  const [OW, OH] = engine.outputSize(current, params[current.id]);
  const stage = $('stage').getBoundingClientRect();
  const dpr = Math.min(window.devicePixelRatio || 1, 2);
  const fitScale = Math.min(1, ((stage.width - 32) * dpr) / (OW * previewScale), ((stage.height - 32) * dpr) / (OH * previewScale));
  canvas.width = Math.max(1, Math.round(OW * previewScale));
  canvas.height = Math.max(1, Math.round(OH * previewScale));
  canvas.style.width = `${(canvas.width * Math.min(1, fitScale)) / dpr}px`;
  canvas.style.height = `${(canvas.height * Math.min(1, fitScale)) / dpr}px`;
}

async function buildPreview() {
  if (!engine || !fullBitmap) return;
  const s0 = previewFit();
  const pw = Math.max(1, Math.round(fullBitmap.width * s0));
  const ph = Math.max(1, Math.round(fullBitmap.height * s0));
  const bmp = await createImageBitmap(fullBitmap, { resizeWidth: pw, resizeHeight: ph, resizeQuality: 'high' });
  if (previewTex) engine.freeSource(previewTex);
  previewTex = engine.makeSource(bmp);
  previewScale = pw / fullBitmap.width;
  bmp.close();
  // Copia más chica para dibujar mientras se arrastran los controles.
  const f = engine.software ? 0.35 : 0.5;
  const dw = Math.max(1, Math.round(pw * f)), dh = Math.max(1, Math.round(ph * f));
  const dbmp = await createImageBitmap(fullBitmap, { resizeWidth: dw, resizeHeight: dh, resizeQuality: 'medium' });
  if (draftTex) engine.freeSource(draftTex);
  draftTex = engine.makeSource(dbmp);
  draftScale = dw / fullBitmap.width;
  dbmp.close();
  if (!loupe) sizeCanvasToPreview();
  requestFrame();
}

async function buildThumbs() {
  if (!engine || !fullBitmap) return;
  const dpr = Math.min(window.devicePixelRatio || 1, 2);
  const long = Math.round(84 * dpr);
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
  canvas.hidden = false;
  hint.hidden = false;
  imgbar.hidden = false;
  hint.textContent = 'Haz clic en la foto para verla al 100 %';
  exportBtn.disabled = false;
  await buildPreview();
  await buildThumbs();
  const mp = (bmp.width * bmp.height) / 1e6;
  info.textContent = `${bmp.width} × ${bmp.height} px (${mp.toFixed(1)} MP)`;
  if (engine.software) setStatus('Listo, pero el navegador dibuja sin la tarjeta gráfica y va lento. Activa la aceleración por hardware en su configuración.', 'warn');
  else setStatus('Listo. Elige un efecto, ajusta y exporta.');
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
  hint.hidden = true;
  imgbar.hidden = true;
  drop.hidden = false;
  exportBtn.disabled = true;
  info.textContent = '';
  for (const fx of EFFECTS) {
    const c = thumbCanvas[fx.id];
    c.hidden = true;
    if (!c.nextElementSibling) {
      const empty = document.createElement('div');
      empty.className = 'empty';
      c.after(empty);
    }
  }
  setStatus('Foto quitada. Elige otra cuando quieras.');
}

function closeLoupe() {
  loupe = null;
  if (loupeTex) engine?.freeSource(loupeTex);
  loupeTex = null;
  canvas.classList.remove('loupe');
  hint.textContent = 'Haz clic en la foto para verla al 100 %';
  sizeCanvasToPreview();
  requestFrame();
}

async function toggleLoupe(ev: MouseEvent) {
  if (!engine || !fullBitmap || busy) return;
  if (loupe) {
    closeLoupe();
    return;
  }
  const [OW, OH] = engine.outputSize(current, params[current.id]);
  const rect = canvas.getBoundingClientRect();
  const fx = (ev.clientX - rect.left) / rect.width;
  const fy = (ev.clientY - rect.top) / rect.height;
  const stage = $('stage').getBoundingClientRect();
  const dpr = Math.min(window.devicePixelRatio || 1, 2);
  const w = Math.min(OW, Math.round((stage.width - 32) * dpr), 2048);
  const h = Math.min(OH, Math.round((stage.height - 32) * dpr), 2048);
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
  hint.textContent = 'Vista al 100 %, igual a la exportación. Clic para volver.';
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
  setStatus('Revelando a resolución completa…');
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
  if (typeof res === 'string') {
    setStatus(`${gpuProblem} ${res}`, 'error');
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
    setStatus(forceGL
      ? 'Usando WebGL2 (forzado). Elige una foto.'
      : 'Usando la tarjeta gráfica con WebGL2, porque este navegador no entrega WebGPU. Elige una foto.');
  } else if (engine.software) {
    setStatus('Sin tarjeta gráfica disponible: se usa el modo de software, que es más lento. Elige una foto.', 'warn');
  } else {
    setStatus(`Tarjeta gráfica lista con WebGPU (texturas de hasta ${engine.maxDim} px). Elige una foto.`);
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
  canvas.addEventListener('click', toggleLoupe);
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
    requestFrame();
  });
  showDate.addEventListener('change', () => { params[current.id].showDate = showDate.checked ? 1 : 0; requestFrame(); });
  // Cambios de geometría (borde de película, 4:3): cambia el tamaño de salida.
  const geometryChanged = () => {
    if (loupe) closeLoupe();
    else sizeCanvasToPreview();
    requestFrame();
    drawThumbs();
  };
  borderBox.addEventListener('change', () => { params[current.id].border = borderBox.checked ? 1 : 0; geometryChanged(); });
  ratioBox.addEventListener('change', () => { params[current.id].ratio43 = ratioBox.checked ? 1 : 0; geometryChanged(); });
  crtBox.addEventListener('change', () => { params[current.id].crt = crtBox.checked ? 1 : 0; buildControls(); requestFrame(); drawThumbs(); });
  osdSel.addEventListener('change', () => { params[current.id].osd = Number(osdSel.value); requestFrame(); });
  dateInput.addEventListener('change', () => { syncDate(); requestFrame(); drawThumbs(); });
  exportBtn.addEventListener('click', doExport);
  formatSel.addEventListener('change', () => { qualityField.hidden = formatSel.value === 'image/png'; });
  let resizeTimer = 0;
  window.addEventListener('resize', () => {
    clearTimeout(resizeTimer);
    resizeTimer = window.setTimeout(() => { if (fullBitmap && !loupe) buildPreview(); }, 200);
  });
}

init();
