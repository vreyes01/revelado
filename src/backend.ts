import { geometry, type EffectDef, type Params } from './effects';

/** Ajustes que no son del efecto: semilla, comparación y fecha. */
export interface Extra {
  seed: number;
  split: number;
  date: [number, number, number]; // año, mes, día
  /** Video en movimiento: segundos desde el inicio y semilla del primer cuadro. */
  time?: number;
  baseSeed?: number;
}

/** Qué parte de la salida se dibuja y a qué escala. */
export interface View {
  scale: number;          // 1 = resolución completa
  srcOrigin: [number, number];
  outOrigin: [number, number];
}

/** Imagen de fuente ya subida a la tarjeta gráfica. */
export interface Source {
  readonly width: number;
  readonly height: number;
}

export const SMALL_LONG = 1024;   // mapas de halación y suavidad
export const BLOOM_LONG = 256;
export const CAM_LONG = 2048;     // resolución de la cámara CCD (unos 3 megapíxeles)
export const VIDEO_LINES = 480;
export const HAL_SIGMA = 0.0045;  // en fracción del lado largo
export const BLOOM_SIGMA = 0.025;
export const SOFT_SIGMA = 0.0025;
export const STREAK_LEN = 0.11;   // largo del destello anamórfico
export const TILE = 2048;
export const U_BYTES = 256;      // tamaño del bloque de parámetros (16 vec4)
export const MARGIN = 64;         // vecindad para la aberración cromática al exportar por mosaicos

export function fit(w: number, h: number, long: number): [number, number] {
  const s = Math.min(1, long / Math.max(w, h));
  return [Math.max(1, Math.round(w * s)), Math.max(1, Math.round(h * s))];
}

/** Tamaño de la imagen de la cámara CCD: múltiplos de 8 para los bloques JPEG. */
export function camSize(W: number, H: number): [number, number] {
  const [cw0, ch0] = fit(W, H, CAM_LONG);
  return [Math.max(8, Math.round(cw0 / 8) * 8), Math.max(8, Math.round(ch0 / 8) * 8)];
}

/** Cuadro de video de 480 líneas con la proporción del área de la foto. */
export function videoSize(w: number, h: number): [number, number] {
  return [Math.max(240, Math.round((VIDEO_LINES * w) / h)), VIDEO_LINES];
}

/** Zona de la fuente que necesita una zona del ojo de pez (misma fórmula que fishMap en los shaders). */
function fishRegion(p: Params, W: number, H: number, side: number, crop: [number, number],
  ox: number, oy: number, w: number, h: number): [number, number, number, number] {
  const tm = 0.35 + 0.8 * p.curvature;
  let x0 = Infinity, y0 = Infinity, x1 = -Infinity, y1 = -Infinity;
  const N = 32;
  for (let j = 0; j <= N; j++) {
    for (let i = 0; i <= N; i++) {
      const qx = (ox + (w * i) / N - side / 2) / (0.47 * side), qy = (oy + (h * j) / N - side / 2) / (0.47 * side);
      const d = Math.hypot(qx, qy) || 1e-6;
      const k = (Math.tan(Math.min(Math.min(d, 1.04) * tm, 1.3)) / Math.tan(tm)) * 0.5 * side;
      const sx = crop[0] + side / 2 + (qx / d) * k, sy = crop[1] + side / 2 + (qy / d) * k;
      x0 = Math.min(x0, sx); x1 = Math.max(x1, sx); y0 = Math.min(y0, sy); y1 = Math.max(y1, sy);
    }
  }
  const m = MARGIN + Math.ceil((Math.max(w, h) / N) * 0.5);
  const X0 = Math.min(W - 1, Math.max(0, Math.floor(x0) - m)), Y0 = Math.min(H - 1, Math.max(0, Math.floor(y0) - m));
  const X1 = Math.min(W, Math.ceil(x1) + m), Y1 = Math.min(H, Math.ceil(y1) + m);
  return [X0, Y0, Math.max(1, X1 - X0), Math.max(1, Y1 - Y0)];
}

/** Un mosaico de la exportación: zona de salida y zona de la fuente que necesita. */
export interface Tile { ox: number; oy: number; w: number; h: number; src: [number, number, number, number] }

/**
 * Lo común a los dos motores (WebGPU y WebGL2): geometría de salida, región de fuente
 * de cada mosaico y los parámetros que reciben los shaders.
 */
export abstract class BaseEngine {
  abstract readonly kind: 'webgpu' | 'webgl2';
  abstract readonly maxDim: number;
  /** true si se dibuja sin la tarjeta gráfica (modo software): mucho más lento. */
  software = false;
  /** Nombre de la tarjeta o del dibujante que informa el navegador. */
  renderer = '';
  protected full: ImageBitmap | null = null;

  get fullSize(): [number, number] {
    return this.full ? [this.full.width, this.full.height] : [0, 0];
  }

  /** Tamaño de salida a resolución completa (cambia en la instantánea por el marco). */
  outputSize(fx: EffectDef, p: Params): [number, number] {
    const [W, H] = this.fullSize;
    const g = geometry(fx, W, H, p);
    return [g.outW, g.outH];
  }

  /** Región de fuente que necesita una zona de salida (a resolución completa), con margen. */
  sourceRegion(fx: EffectDef, p: Params, ox: number, oy: number, w: number, h: number): [number, number, number, number] {
    const [W, H] = this.fullSize;
    const g = geometry(fx, W, H, p);
    if (fx.fisheye) return fishRegion(p, W, H, g.outW, g.crop, ox, oy, w, h);
    const x0 = Math.max(0, Math.floor(ox - g.rect[0] + g.crop[0]) - MARGIN);
    const y0 = Math.max(0, Math.floor(oy - g.rect[1] + g.crop[1]) - MARGIN);
    const x1 = Math.min(W, Math.ceil(ox + w - g.rect[0] + g.crop[0]) + MARGIN);
    const y1 = Math.min(H, Math.ceil(oy + h - g.rect[1] + g.crop[1]) + MARGIN);
    if (x1 <= x0 || y1 <= y0) return [0, 0, 1, 1];
    return [x0, y0, x1 - x0, y1 - y0];
  }

  /** Reparte la exportación en mosaicos. `T` es el lado de cada uno y `S` el de la textura de fuente. */
  protected plan(fx: EffectDef, p: Params): { T: number; S: number; tiles: Tile[] } {
    const [OW, OH] = this.outputSize(fx, p);
    // El ojo de pez comprime las orillas: un mosaico puede leer hasta tres veces su tamaño.
    const T = fx.fisheye ? Math.min(1024, Math.floor((this.maxDim - 4 * MARGIN) / 3)) : Math.min(TILE, this.maxDim - 2 * MARGIN);
    const tiles: Tile[] = [];
    let S = fx.fisheye ? 1 : T + 2 * MARGIN;
    for (let oy = 0; oy < OH; oy += T) {
      for (let ox = 0; ox < OW; ox += T) {
        const w = Math.min(T, OW - ox), h = Math.min(T, OH - oy);
        const src = this.sourceRegion(fx, p, ox, oy, w, h);
        S = Math.max(S, src[2], src[3]);
        tiles.push({ ox, oy, w, h, src });
      }
    }
    return { T, S, tiles };
  }

  /** Parámetros del shader para una vista (16 vec4, mismo orden que uniforms.wgsl). */
  protected uniforms(fx: EffectDef, p: Params, x: Extra, v: View): Float32Array<ArrayBuffer> {
    const [W, H] = this.fullSize;
    const g = geometry(fx, W, H, p);
    const border = fx.canBorder && p.border > 0.5 ? 1 : 0;
    const s = v.scale;
    const rect = g.rect.map((n) => n * s);
    return new Float32Array([
      v.outOrigin[0], v.outOrigin[1], g.outW * s, g.outH * s,
      rect[0], rect[1], rect[2], rect[3],
      v.srcOrigin[0], v.srcOrigin[1], g.crop[0] * s, g.crop[1] * s,
      W * s, H * s, 1 / Math.max(rect[2], rect[3]), x.seed,
      fx.id, p.intensity, x.split, Math.pow(2, p.exposure),
      p.temperature, p.grain, p.grainSize, p.halation,
      p.bloom, p.vignette, p.softness, p.tone,
      p.flash, p.bleed, p.tracking, p.noise,
      x.date[0], x.date[1], x.date[2], fx.hasDate ? p.showDate : 0,
      p.sharpen, p.quality, p.aberration, p.chemistry,
      p.leak, p.dust, border, p.crtGlow,
      p.composite, p.wear, p.generation, p.osd,
      fx.id === 11 ? 1 : p.crt, p.curvature, p.scanlines, p.mask,
      p.gate, fx.super8 ? 1 : 0, fx.plate ? 1 : 0, p.palette,
      p.dot, p.inkColor, p.misreg, p.dotGain,
      x.time ?? 0, x.baseSeed ?? x.seed, x.time === undefined ? 0 : 1, 0,
    ]);
  }

  /**
   * Clave de los mapas auxiliares: si no cambia, no hay que recalcularlos. Así, mover un
   * control como el grano o la intensidad solo repite el pase final, que es barato.
   */
  protected auxKey(fx: EffectDef, p: Params, x: Extra): string {
    if (fx.aux === 'film' || fx.aux === 'cine') return `${fx.aux}|${p.exposure}`;
    const u = this.uniforms(fx, p, x, { scale: 1, srcOrigin: [0, 0], outOrigin: [0, 0] });
    u[17] = 0; // intensidad
    u[18] = 0; // comparación antes/después
    // La tele de tubo se dibuja en el pase final: sus controles no rehacen la señal de video.
    u[43] = 0;
    u.fill(0, 48, 52);
    return `${fx.aux}|${Array.from(u).join(',')}`;
  }

  abstract setImage(full: ImageBitmap): Promise<void>;
  /** Suelta la imagen y sus mapas para liberar memoria de la tarjeta. */
  abstract clearImage(): void;
  abstract makeSource(bitmap: ImageBitmap): Source;
  abstract freeSource(src: Source): void;
  /** Prepara un canvas para mostrar resultados. Devuelve null si no se pudo. */
  abstract attach(canvas: HTMLCanvasElement): unknown;
  abstract render(target: unknown, fx: EffectDef, p: Params, x: Extra, src: Source,
    scale: number, srcOrigin?: [number, number], outOrigin?: [number, number]): void;
  abstract export(fx: EffectDef, p: Params, x: Extra, type: string, quality: number, onProgress: (f: number) => void): Promise<Blob>;
  abstract onError(cb: (msg: string) => void): void;
  /** Espera a que la tarjeta termine lo enviado (solo para medir con ?debug). */
  abstract finish(): Promise<void>;
}
