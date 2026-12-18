import './style.css';
import { Engine, type FilmParams } from './gpu/engine';

interface Slider {
  key: keyof FilmParams;
  label: string;
  min: number;
  max: number;
  step: number;
  value: number;
  format: (v: number) => string;
}

const pct = (v: number) => `${Math.round(v * 100)} %`;
const SLIDERS: Slider[] = [
  { key: 'intensity', label: 'Intensidad', min: 0, max: 1, step: 0.01, value: 1, format: pct },
  { key: 'exposure', label: 'Exposición', min: -2, max: 2, step: 0.05, value: 0, format: (v) => `${v > 0 ? '+' : ''}${v.toFixed(2)} EV` },
  { key: 'temperature', label: 'Temperatura', min: -1, max: 1, step: 0.01, value: 0, format: (v) => (v === 0 ? 'neutra' : v > 0 ? `cálida ${pct(v)}` : `fría ${pct(-v)}`) },
  { key: 'grain', label: 'Grano', min: 0, max: 2, step: 0.01, value: 1, format: pct },
  { key: 'grainSize', label: 'Tamaño del grano', min: 0.5, max: 2.5, step: 0.01, value: 1, format: (v) => `${v.toFixed(2)}×` },
  { key: 'halation', label: 'Halación', min: 0, max: 2, step: 0.01, value: 1, format: pct },
  { key: 'bloom', label: 'Brillo difuso', min: 0, max: 2, step: 0.01, value: 0.6, format: pct },
  { key: 'vignette', label: 'Viñeta', min: 0, max: 1.5, step: 0.01, value: 0.4, format: pct },
  { key: 'split', label: 'Antes / después', min: 0, max: 1, step: 0.01, value: 0, format: (v) => (v === 0 ? 'apagado' : pct(v)) },
];

const $ = <T extends HTMLElement>(id: string) => document.getElementById(id) as T;
const status = $('status');
const canvas = $<HTMLCanvasElement>('view');
const drop = $('drop');
const hint = $('hint');
const exportBtn = $<HTMLButtonElement>('export');
const info = $('info');
const progress = $('progress');
const bar = $('bar');
const formatSel = $<HTMLSelectElement>('format');
const qualityInput = $<HTMLInputElement>('quality');
const qualityField = $('qualityField');

const params: FilmParams = Object.fromEntries(SLIDERS.map((s) => [s.key, s.value])) as unknown as FilmParams;
params.seed = 1;

let engine: Engine | null = null;
let gpuCtx: GPUCanvasContext | null = null;
let fileName = 'foto';
let previewTex: GPUTexture | null = null;
let loupeTex: GPUTexture | null = null;
let loupe: { x: number; y: number; w: number; h: number } | null = null;
let busy = false;
let frameRequested = false;

function setStatus(text: string, kind: 'ok' | 'warn' | 'error' = 'ok') {
  status.textContent = text;
  status.dataset.kind = kind;
}

function buildControls() {
  const box = $('controls');
  box.innerHTML = '';
  for (const s of SLIDERS) {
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
    input.value = String(params[s.key]);
    input.dataset.key = s.key;
    const sync = () => {
      const v = Number(input.value);
      (params[s.key] as number) = v;
      val.textContent = s.format(v);
      requestFrame();
    };
    input.addEventListener('input', sync);
    input.addEventListener('dblclick', () => { input.value = String(s.value); sync(); });
    val.textContent = s.format(params[s.key] as number);
    wrap.append(head, input);
    box.append(wrap);
  }
}

function requestFrame() {
  if (frameRequested) return;
  frameRequested = true;
  requestAnimationFrame(() => {
    frameRequested = false;
    draw();
  });
}

function draw() {
  if (!engine || !gpuCtx) return;
  const [W, H] = engine.fullSize;
  if (loupe && loupeTex) {
    engine.render(gpuCtx, loupeTex, params, { originX: loupe.x, originY: loupe.y, dimsW: W, dimsH: H });
  } else if (previewTex) {
    engine.render(gpuCtx, previewTex, params, { originX: 0, originY: 0, dimsW: previewTex.width, dimsH: previewTex.height });
  }
}

/** Tamaño de la vista previa: el espacio disponible en píxeles reales de pantalla. */
function previewSize(W: number, H: number): [number, number] {
  const stage = $('stage').getBoundingClientRect();
  const dpr = Math.min(window.devicePixelRatio || 1, 2);
  const maxW = Math.max(200, (stage.width - 32) * dpr);
  const maxH = Math.max(200, (stage.height - 32) * dpr);
  const s = Math.min(1, maxW / W, maxH / H, 2048 / Math.max(W, H));
  return [Math.max(1, Math.round(W * s)), Math.max(1, Math.round(H * s))];
}

async function buildPreview() {
  if (!engine) return;
  const [W, H] = engine.fullSize;
  const [pw, ph] = previewSize(W, H);
  const bmp = await createImageBitmap(fullBitmap!, { resizeWidth: pw, resizeHeight: ph, resizeQuality: 'high' });
  previewTex?.destroy();
  previewTex = engine.uploadSrgb(bmp);
  bmp.close();
  if (!loupe) {
    canvas.width = pw;
    canvas.height = ph;
  }
  requestFrame();
}

let fullBitmap: ImageBitmap | null = null;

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
  await engine.setImage(bmp);
  drop.hidden = true;
  canvas.hidden = false;
  hint.hidden = false;
  exportBtn.disabled = false;
  await buildPreview();
  const mp = (bmp.width * bmp.height) / 1e6;
  info.textContent = `${bmp.width} × ${bmp.height} px (${mp.toFixed(1)} MP)`;
  setStatus('Listo. Ajusta y exporta cuando quieras.');
}

async function toggleLoupe(ev: MouseEvent) {
  if (!engine || !fullBitmap || busy) return;
  if (loupe) {
    loupe = null;
    loupeTex?.destroy();
    loupeTex = null;
    canvas.classList.remove('loupe');
    hint.textContent = 'Haz clic en la foto para verla al 100 %';
    await buildPreview();
    return;
  }
  const [W, H] = engine.fullSize;
  const rect = canvas.getBoundingClientRect();
  const fx = (ev.clientX - rect.left) / rect.width;
  const fy = (ev.clientY - rect.top) / rect.height;
  const stage = $('stage').getBoundingClientRect();
  const dpr = Math.min(window.devicePixelRatio || 1, 2);
  const w = Math.min(W, Math.round((stage.width - 32) * dpr), 2048);
  const h = Math.min(H, Math.round((stage.height - 32) * dpr), 2048);
  const x = Math.round(Math.min(Math.max(fx * W - w / 2, 0), W - w));
  const y = Math.round(Math.min(Math.max(fy * H - h / 2, 0), H - h));
  const crop = await createImageBitmap(fullBitmap, x, y, w, h);
  loupeTex?.destroy();
  loupeTex = engine.uploadSrgb(crop);
  crop.close();
  loupe = { x, y, w, h };
  canvas.width = w;
  canvas.height = h;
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
    const blob = await engine.export(params, type, q, (f) => { bar.style.width = `${Math.round(f * 100)}%`; });
    const ext = type === 'image/png' ? 'png' : type === 'image/webp' ? 'webp' : 'jpg';
    const a = document.createElement('a');
    a.href = URL.createObjectURL(blob);
    a.download = `${fileName}-revelado.${ext}`;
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

async function init() {
  buildControls();
  const res = await Engine.create();
  if (typeof res === 'string') {
    setStatus(res, 'error');
    drop.classList.add('disabled');
    return;
  }
  engine = res;
  engine.device.addEventListener('uncapturederror', (e) => {
    console.error((e as GPUUncapturedErrorEvent).error.message);
    setStatus(`Error de la tarjeta gráfica: ${(e as GPUUncapturedErrorEvent).error.message}`, 'error');
  });
  engine.device.lost.then((l) => setStatus(`Se perdió la tarjeta gráfica (${l.message}). Recarga la página.`, 'error'));
  gpuCtx = canvas.getContext('webgpu');
  if (!gpuCtx) {
    setStatus('No se pudo usar WebGPU en el lienzo.', 'error');
    return;
  }
  gpuCtx.configure({ device: engine.device, format: engine.canvasFormat, alphaMode: 'opaque' });
  setStatus(`Tarjeta gráfica lista (texturas de hasta ${engine.maxDim} px). Elige una foto.`);

  $<HTMLInputElement>('file').addEventListener('change', (e) => {
    const f = (e.target as HTMLInputElement).files?.[0];
    if (f) loadFile(f);
  });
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
  $('vary').addEventListener('click', () => { params.seed = (params.seed % 9973) + 1 + Math.floor(Math.random() * 1000); requestFrame(); });
  $('reset').addEventListener('click', () => {
    for (const s of SLIDERS) (params[s.key] as number) = s.value;
    buildControls();
    requestFrame();
  });
  exportBtn.addEventListener('click', doExport);
  formatSel.addEventListener('change', () => { qualityField.hidden = formatSel.value === 'image/png'; });
  let resizeTimer = 0;
  window.addEventListener('resize', () => {
    clearTimeout(resizeTimer);
    resizeTimer = window.setTimeout(() => { if (fullBitmap && !loupe) buildPreview(); }, 200);
  });
}

init();
