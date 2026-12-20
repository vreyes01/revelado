// Video en movimiento para los efectos de video (VHS y tele de tubo): cada cuadro cambia la
// semilla del ruido y avanza el tiempo, y se graba como video (MP4 o WebM) o como GIF.
import type { BaseEngine, Extra } from './backend';
import type { EffectDef, Params } from './effects';

export const CLIP = {
  video: { height: 720, fps: 30, seconds: 4 },
  gif: { height: 360, fps: 15, seconds: 2 },
};

/** Parámetros de un cuadro: ruido nuevo en cada cuadro y el tiempo que avanza. */
export function motionExtra(base: Extra, seconds: number, fps = 30): Extra {
  const frame = Math.floor(seconds * fps);
  return { ...base, seed: base.seed + frame * 101, time: seconds, baseSeed: base.seed };
}

/** Formato de video que este navegador puede grabar, o null si no puede grabar video. */
export function videoType(): string | null {
  if (typeof MediaRecorder === 'undefined') return null;
  const types = ['video/mp4;codecs=avc1.42E01F', 'video/mp4', 'video/webm;codecs=vp9', 'video/webm;codecs=vp8', 'video/webm'];
  return types.find((t) => MediaRecorder.isTypeSupported(t)) ?? null;
}

const sleep = (ms: number) => new Promise((r) => setTimeout(r, ms));
const even = (v: number) => Math.max(2, Math.round(v / 2) * 2);

export async function exportClip(engine: BaseEngine, fx: EffectDef, p: Params, extra: Extra, full: ImageBitmap,
  kind: 'video' | 'gif', onProgress: (f: number) => void): Promise<{ blob: Blob; ext: string }> {
  const cfg = CLIP[kind];
  const [OW, OH] = engine.outputSize(fx, p);
  const H = even(Math.min(cfg.height, OH));
  const scale = H / OH;
  const W = even(OW * scale);
  const sw = Math.max(1, Math.round(full.width * scale));
  const sh = Math.max(1, Math.round(full.height * scale));
  const bmp = await createImageBitmap(full, { resizeWidth: sw, resizeHeight: sh, resizeQuality: 'high' });
  const src = engine.makeSource(bmp);
  bmp.close();
  try {
    // Lienzo donde dibuja la tarjeta y copia 2D desde donde se graba o se leen los píxeles.
    const rc = document.createElement('canvas');
    rc.width = W; rc.height = H;
    const target = engine.attach(rc);
    if (!target) throw new Error('no se pudo preparar el lienzo del video');
    const oc = document.createElement('canvas');
    oc.width = W; oc.height = H;
    const octx = oc.getContext('2d', { willReadFrequently: kind === 'gif' });
    if (!octx) throw new Error('no se pudo preparar el lienzo del video');
    const n = cfg.fps * cfg.seconds;
    const frame = (i: number) => {
      engine.render(target, fx, p, motionExtra({ ...extra, split: 0 }, i / cfg.fps, cfg.fps), src, scale);
      octx.drawImage(rc, 0, 0);
    };

    if (kind === 'gif') {
      const frames: Uint8ClampedArray[] = [];
      for (let i = 0; i < n; i++) {
        frame(i);
        frames.push(octx.getImageData(0, 0, W, H).data);
        onProgress((i + 1) / n * 0.6);
        await sleep(0);
      }
      const blob = await encodeGif(frames, W, H, Math.round(100 / cfg.fps), (f) => onProgress(0.6 + 0.4 * f));
      return { blob, ext: 'gif' };
    }

    const type = videoType();
    if (!type) throw new Error('este navegador no puede grabar video; prueba con el GIF');
    const stream = oc.captureStream(0);
    const track = stream.getVideoTracks()[0] as CanvasCaptureMediaStreamTrack;
    const rec = new MediaRecorder(stream, { mimeType: type, videoBitsPerSecond: 8_000_000 });
    const chunks: Blob[] = [];
    rec.ondataavailable = (e) => { if (e.data.size) chunks.push(e.data); };
    const stopped = new Promise<void>((r) => { rec.onstop = () => r(); });
    frame(0);
    rec.start();
    // El grabador marca cada cuadro con la hora real, así que se dibujan al ritmo del video.
    const t0 = performance.now();
    for (let i = 0; i < n; i++) {
      if (i > 0) frame(i);
      track.requestFrame();
      onProgress((i + 1) / n);
      await sleep(Math.max(0, t0 + ((i + 1) * 1000) / cfg.fps - performance.now()));
    }
    rec.stop();
    await stopped;
    stream.getTracks().forEach((t) => t.stop());
    const blob = new Blob(chunks, { type: type.split(';')[0] });
    return { blob, ext: type.includes('mp4') ? 'mp4' : 'webm' };
  } finally {
    engine.freeSource(src);
  }
}

// ---------- GIF ----------

/** Paleta de 256 colores por corte de la mediana, con muestras de todos los cuadros. */
function palette(frames: Uint8ClampedArray[]): Uint8Array {
  const samples: number[] = [];
  const total = frames.length * (frames[0].length / 4);
  const step = Math.max(1, Math.floor(total / 60000));
  let k = 0;
  for (const f of frames) {
    for (let i = 0; i < f.length; i += 4) {
      if (k++ % step === 0) samples.push((f[i] << 16) | (f[i + 1] << 8) | f[i + 2]);
    }
  }
  type Box = { px: number[]; ch: number; range: number };
  const measure = (px: number[]): Box => {
    const lo = [255, 255, 255], hi = [0, 0, 0];
    for (const c of px) {
      const v = [(c >> 16) & 255, (c >> 8) & 255, c & 255];
      for (let j = 0; j < 3; j++) { if (v[j] < lo[j]) lo[j] = v[j]; if (v[j] > hi[j]) hi[j] = v[j]; }
    }
    const r = [hi[0] - lo[0], hi[1] - lo[1], hi[2] - lo[2]];
    const ch = r[0] >= r[1] && r[0] >= r[2] ? 0 : r[1] >= r[2] ? 1 : 2;
    return { px, ch, range: r[ch] };
  };
  const boxes: Box[] = [measure(samples)];
  while (boxes.length < 256) {
    let best = -1, score = 0;
    boxes.forEach((b, i) => { const s = b.range * Math.sqrt(b.px.length); if (b.px.length > 1 && s > score) { score = s; best = i; } });
    if (best < 0) break;
    const b = boxes[best];
    const sh = 16 - 8 * b.ch;
    b.px.sort((x, y) => ((x >> sh) & 255) - ((y >> sh) & 255));
    const mid = b.px.length >> 1;
    boxes.splice(best, 1, measure(b.px.slice(0, mid)), measure(b.px.slice(mid)));
  }
  const pal = new Uint8Array(768);
  boxes.forEach((b, i) => {
    let r = 0, g = 0, bl = 0;
    for (const c of b.px) { r += (c >> 16) & 255; g += (c >> 8) & 255; bl += c & 255; }
    const n = Math.max(1, b.px.length);
    pal[i * 3] = Math.round(r / n); pal[i * 3 + 1] = Math.round(g / n); pal[i * 3 + 2] = Math.round(bl / n);
  });
  return pal;
}

/** Compresión LZW de GIF con tamaño mínimo de código 8. */
function lzw(idx: Uint8Array, out: number[]): void {
  const table = new Int32Array(4096 * 256).fill(-1);
  const clear = 256, eoi = 257;
  let next = 258, size = 9;
  let cur = 0, bits = 0;
  const block: number[] = [];
  const flushBlock = () => { out.push(block.length, ...block); block.length = 0; };
  const write = (code: number) => {
    cur |= code << bits;
    bits += size;
    while (bits >= 8) {
      block.push(cur & 255);
      if (block.length === 255) flushBlock();
      cur >>>= 8;
      bits -= 8;
    }
  };
  write(clear);
  let prefix = idx[0];
  for (let i = 1; i < idx.length; i++) {
    const k = idx[i];
    const key = prefix * 256 + k;
    const hit = table[key];
    if (hit >= 0) { prefix = hit; continue; }
    write(prefix);
    if (next < 4096) {
      table[key] = next++;
      if (next > 1 << size && size < 12) size++;
    } else {
      write(clear);
      table.fill(-1);
      next = 258;
      size = 9;
    }
    prefix = k;
  }
  write(prefix);
  write(eoi);
  if (bits > 0) { block.push(cur & 255); if (block.length === 255) flushBlock(); }
  if (block.length) flushBlock();
  out.push(0);
}

export async function encodeGif(frames: Uint8ClampedArray[], w: number, h: number, delayCs: number,
  onProgress: (f: number) => void): Promise<Blob> {
  const pal = palette(frames);
  const cache = new Int16Array(32768).fill(-1);
  const nearest = (r: number, g: number, b: number) => {
    const key = ((r >> 3) << 10) | ((g >> 3) << 5) | (b >> 3);
    let c = cache[key];
    if (c >= 0) return c;
    let best = 0, bd = Infinity;
    for (let i = 0; i < 256; i++) {
      const dr = pal[i * 3] - r, dg = pal[i * 3 + 1] - g, db = pal[i * 3 + 2] - b;
      const d = 2 * dr * dr + 4 * dg * dg + 3 * db * db;
      if (d < bd) { bd = d; best = i; }
    }
    cache[key] = best;
    return best;
  };
  const parts: BlobPart[] = [];
  const head: number[] = [];
  const u16 = (v: number) => head.push(v & 255, (v >> 8) & 255);
  for (const ch of 'GIF89a') head.push(ch.charCodeAt(0));
  u16(w); u16(h);
  head.push(0xf7, 0, 0, ...pal);
  // Repetir sin fin.
  head.push(0x21, 0xff, 0x0b, ...Array.from('NETSCAPE2.0', (c) => c.charCodeAt(0)), 0x03, 0x01, 0, 0, 0);
  parts.push(new Uint8Array(head));
  const idx = new Uint8Array(w * h);
  for (let f = 0; f < frames.length; f++) {
    const px = frames[f];
    for (let i = 0, j = 0; i < idx.length; i++, j += 4) idx[i] = nearest(px[j], px[j + 1], px[j + 2]);
    const out: number[] = [0x21, 0xf9, 0x04, 0x04, delayCs & 255, (delayCs >> 8) & 255, 0, 0,
      0x2c, 0, 0, 0, 0, w & 255, (w >> 8) & 255, h & 255, (h >> 8) & 255, 0, 8];
    lzw(idx, out);
    parts.push(new Uint8Array(out));
    onProgress((f + 1) / frames.length);
    await sleep(0);
  }
  parts.push(new Uint8Array([0x3b]));
  return new Blob(parts, { type: 'image/gif' });
}
