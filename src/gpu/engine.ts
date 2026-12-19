import commonWgsl from './common.wgsl?raw';
import uniformsWgsl from './uniforms.wgsl?raw';
import textWgsl from './text.wgsl?raw';
import glowWgsl from './glow.wgsl?raw';
import vhsWgsl from './vhs.wgsl?raw';
import ccdWgsl from './ccd.wgsl?raw';
import finalWgsl from './final.wgsl?raw';
import { geometry, type EffectDef, type Params } from '../effects';

/** Ajustes que no son del efecto: semilla, comparación y fecha. */
export interface Extra {
  seed: number;
  split: number;
  date: [number, number, number]; // año, mes, día
}

/** Qué parte de la salida se dibuja y a qué escala. */
interface View {
  scale: number;          // 1 = resolución completa
  srcOrigin: [number, number];
  outOrigin: [number, number];
}

const SMALL_LONG = 1024;   // mapas de halación y suavidad
const BLOOM_LONG = 256;
const CAM_LONG = 2048;     // resolución de la cámara CCD (unos 3 megapíxeles)
const VIDEO_LINES = 480;
const HAL_SIGMA = 0.0045;  // en fracción del lado largo
const BLOOM_SIGMA = 0.025;
const SOFT_SIGMA = 0.0025;
const TILE = 2048;
const MARGIN = 64;         // vecindad para la aberración cromática al exportar por mosaicos

function fit(w: number, h: number, long: number): [number, number] {
  const s = Math.min(1, long / Math.max(w, h));
  return [Math.max(1, Math.round(w * s)), Math.max(1, Math.round(h * s))];
}

export class Engine {
  readonly device: GPUDevice;
  readonly canvasFormat: GPUTextureFormat;
  readonly maxDim: number;
  private sampler: GPUSampler;
  private auxLayout: GPUBindGroupLayout;
  private finalLayout: GPUBindGroupLayout;
  private pipes: Record<string, GPURenderPipeline> = {};
  private finalU: GPUBuffer;
  private auxU: GPUBuffer;
  private glowU: GPUBuffer[];
  private dummy: GPUTexture;

  private full: ImageBitmap | null = null;
  private tex: Record<string, GPUTexture> = {};

  private constructor(device: GPUDevice, canvasFormat: GPUTextureFormat) {
    this.device = device;
    this.canvasFormat = canvasFormat;
    this.maxDim = device.limits.maxTextureDimension2D;
    this.sampler = device.createSampler({ magFilter: 'linear', minFilter: 'linear', addressModeU: 'clamp-to-edge', addressModeV: 'clamp-to-edge' });

    const F = GPUShaderStage.FRAGMENT;
    const texEntry = (binding: number): GPUBindGroupLayoutEntry => ({ binding, visibility: F, texture: { sampleType: 'float' } });
    this.auxLayout = device.createBindGroupLayout({
      entries: [{ binding: 0, visibility: F, buffer: {} }, { binding: 1, visibility: F, sampler: {} }, texEntry(2)],
    });
    this.finalLayout = device.createBindGroupLayout({
      entries: [{ binding: 0, visibility: F, buffer: {} }, { binding: 1, visibility: F, sampler: {} }, texEntry(2), texEntry(3), texEntry(4), texEntry(5)],
    });
    const auxPL = device.createPipelineLayout({ bindGroupLayouts: [this.auxLayout] });
    const finalPL = device.createPipelineLayout({ bindGroupLayouts: [this.finalLayout] });

    const mod = (label: string, code: string) => device.createShaderModule({ label, code });
    const glowM = mod('brillo', commonWgsl + glowWgsl);
    const vhsM = mod('vhs', commonWgsl + uniformsWgsl + textWgsl + vhsWgsl);
    const ccdM = mod('ccd', commonWgsl + uniformsWgsl + textWgsl + ccdWgsl);
    const finalM = mod('final', commonWgsl + uniformsWgsl + textWgsl + finalWgsl);

    const mk = (module: GPUShaderModule, entry: string, format: GPUTextureFormat, layout: GPUPipelineLayout) =>
      device.createRenderPipeline({
        label: entry, layout,
        vertex: { module, entryPoint: 'vs' },
        fragment: { module, entryPoint: entry, targets: [{ format }] },
        primitive: { topology: 'triangle-list' },
      });
    for (const e of ['threshold', 'blur', 'copy']) this.pipes[e] = mk(glowM, e, 'rgba16float', auxPL);
    for (const e of ['vhsPrep', 'vhsLine']) this.pipes[e] = mk(vhsM, e, 'rgba16float', auxPL);
    for (const e of ['ccdSensor', 'ccdYcc', 'dctRows', 'dctColsQuant', 'idctCols', 'idctRows']) this.pipes[e] = mk(ccdM, e, 'rgba16float', auxPL);
    this.pipes.finalCanvas = mk(finalM, 'fs', canvasFormat, finalPL);
    this.pipes.finalExport = mk(finalM, 'fs', 'rgba8unorm', finalPL);

    const ub = (size: number) => device.createBuffer({ size, usage: GPUBufferUsage.UNIFORM | GPUBufferUsage.COPY_DST });
    this.finalU = ub(160);
    this.auxU = ub(160);
    this.glowU = Array.from({ length: 9 }, () => ub(32));
    this.dummy = device.createTexture({ size: [1, 1], format: 'rgba16float', usage: GPUTextureUsage.TEXTURE_BINDING });
  }

  /** Devuelve el motor, o un texto que explica por qué no hay WebGPU. */
  static async create(): Promise<Engine | string> {
    if (!('gpu' in navigator) || !navigator.gpu) {
      return 'Este navegador no tiene WebGPU. Prueba con Chrome o Edge actualizados, Safari 26 o Firefox en Windows.';
    }
    // Algunos equipos no entregan adaptador con ciertas opciones: se prueba con varias,
    // y al final con el adaptador de software si el navegador lo ofrece.
    const attempts: Array<GPURequestAdapterOptions | undefined> = [
      { powerPreference: 'high-performance' },
      undefined,
      { powerPreference: 'low-power' },
      { forceFallbackAdapter: true },
    ];
    let adapter: GPUAdapter | null = null;
    for (const opts of attempts) {
      try {
        adapter = await navigator.gpu.requestAdapter(opts);
      } catch {
        adapter = null;
      }
      if (adapter) break;
    }
    if (!adapter) {
      return 'El navegador tiene WebGPU, pero no deja usar la tarjeta gráfica. Revisa que la aceleración por hardware esté activada en la configuración del navegador y que los drivers de video estén al día.';
    }
    let device: GPUDevice;
    try {
      device = await adapter.requestDevice({
        requiredLimits: { maxTextureDimension2D: adapter.limits.maxTextureDimension2D },
      });
    } catch {
      device = await adapter.requestDevice();
    }
    const engine = new Engine(device, navigator.gpu.getPreferredCanvasFormat());
    engine.software = Boolean((adapter.info as GPUAdapterInfo & { isFallbackAdapter?: boolean }).isFallbackAdapter);
    return engine;
  }

  /** true si se usa el adaptador de software (más lento). */
  software = false;

  get fullSize(): [number, number] {
    return this.full ? [this.full.width, this.full.height] : [0, 0];
  }

  /** Sube una textura sRGB desde un bitmap (la GPU la lee como luz lineal). */
  uploadSrgb(bitmap: ImageBitmap): GPUTexture {
    const tex = this.device.createTexture({
      size: [bitmap.width, bitmap.height], format: 'rgba8unorm-srgb',
      usage: GPUTextureUsage.TEXTURE_BINDING | GPUTextureUsage.COPY_DST | GPUTextureUsage.RENDER_ATTACHMENT,
    });
    this.device.queue.copyExternalImageToTexture({ source: bitmap }, { texture: tex }, [bitmap.width, bitmap.height]);
    return tex;
  }

  async setImage(full: ImageBitmap): Promise<void> {
    this.full = full;
    for (const t of Object.values(this.tex)) t.destroy();
    this.tex = {};
    const W = full.width, H = full.height;
    const rt = (w: number, h: number) => this.device.createTexture({
      size: [w, h], format: 'rgba16float', usage: GPUTextureUsage.TEXTURE_BINDING | GPUTextureUsage.RENDER_ATTACHMENT,
    });

    const [sw, sh] = fit(W, H, SMALL_LONG);
    const small = await createImageBitmap(full, { resizeWidth: sw, resizeHeight: sh, resizeQuality: 'high' });
    this.tex.small = this.uploadSrgb(small);
    small.close();
    this.tex.halA = rt(sw, sh); this.tex.halB = rt(sw, sh);
    this.tex.softA = rt(sw, sh); this.tex.softB = rt(sw, sh);
    const [bw, bh] = fit(W, H, BLOOM_LONG);
    this.tex.bloomA = rt(bw, bh); this.tex.bloomB = rt(bw, bh);

    // Cámara CCD: medidas múltiplos de 8 para los bloques JPEG.
    const [cw0, ch0] = fit(W, H, CAM_LONG);
    const cw = Math.max(8, Math.round(cw0 / 8) * 8), ch = Math.max(8, Math.round(ch0 / 8) * 8);
    const cam = await createImageBitmap(full, { resizeWidth: cw, resizeHeight: ch, resizeQuality: 'high' });
    this.tex.cam = this.uploadSrgb(cam);
    cam.close();
    this.tex.camA = rt(cw, ch); this.tex.camB = rt(cw, ch);

    const vh = VIDEO_LINES, vw = Math.max(240, Math.round((VIDEO_LINES * W) / H));
    this.tex.vidA = rt(vw, vh); this.tex.vidB = rt(vw, vh);
  }

  /** Arma los parámetros del shader para una vista. */
  private uniforms(fx: EffectDef, p: Params, x: Extra, v: View): Float32Array<ArrayBuffer> {
    const [W, H] = this.fullSize;
    const g = geometry(fx, W, H);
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
    ]);
  }

  private pass(enc: GPUCommandEncoder, pipe: string, ub: GPUBuffer, input: GPUTexture, output: GPUTexture): void {
    const bg = this.device.createBindGroup({
      layout: this.auxLayout,
      entries: [{ binding: 0, resource: { buffer: ub } }, { binding: 1, resource: this.sampler }, { binding: 2, resource: input.createView() }],
    });
    const rp = enc.beginRenderPass({ colorAttachments: [{ view: output.createView(), loadOp: 'clear', storeOp: 'store', clearValue: [0, 0, 0, 1] }] });
    rp.setPipeline(this.pipes[pipe]);
    rp.setBindGroup(0, bg);
    rp.draw(3);
    rp.end();
  }

  /** Calcula los mapas auxiliares del efecto para la imagen entera. */
  private prepare(enc: GPUCommandEncoder, fx: EffectDef, p: Params, x: Extra): GPUTexture[] {
    const t = this.tex;
    const expo = Math.pow(2, p.exposure);
    if (fx.aux === 'film') {
      const L = (tx: GPUTexture) => Math.max(tx.width, tx.height);
      const glow: Array<[string, GPUTexture, GPUTexture, number[]]> = [
        ['threshold', t.small, t.halA, [0, 0, 0, 0.7, expo, 0]],
        ['blur', t.halA, t.halB, [1, 0, HAL_SIGMA * L(t.halA), 0, 0, 0]],
        ['blur', t.halB, t.halA, [0, 1, HAL_SIGMA * L(t.halA), 0, 0, 0]],
        ['threshold', t.small, t.bloomA, [0, 0, 0, 0.75, expo, 1]],
        ['blur', t.bloomA, t.bloomB, [1, 0, BLOOM_SIGMA * L(t.bloomA), 0, 0, 0]],
        ['blur', t.bloomB, t.bloomA, [0, 1, BLOOM_SIGMA * L(t.bloomA), 0, 0, 0]],
        ['copy', t.small, t.softA, [0, 0, 0, 0, expo, 1]],
        ['blur', t.softA, t.softB, [1, 0, SOFT_SIGMA * L(t.softA), 0, 0, 0]],
        ['blur', t.softB, t.softA, [0, 1, SOFT_SIGMA * L(t.softA), 0, 0, 0]],
      ];
      glow.forEach(([pipe, input, output, prm], i) => {
        this.device.queue.writeBuffer(this.glowU[i], 0, new Float32Array([output.width, output.height, ...prm]));
        this.pass(enc, pipe, this.glowU[i], input, output);
      });
      return [t.halA, t.bloomA, t.softA];
    }
    const u = this.uniforms(fx, p, x, { scale: 1, srcOrigin: [0, 0], outOrigin: [0, 0] });
    if (fx.aux === 'vhs') {
      u[2] = t.vidA.width; u[3] = t.vidA.height;
      this.device.queue.writeBuffer(this.auxU, 0, u);
      this.pass(enc, 'vhsPrep', this.auxU, t.small, t.vidA);
      this.pass(enc, 'vhsLine', this.auxU, t.vidA, t.vidB);
      return [t.vidB, this.dummy, this.dummy];
    }
    u[2] = t.camA.width; u[3] = t.camA.height;
    this.device.queue.writeBuffer(this.auxU, 0, u);
    this.pass(enc, 'ccdSensor', this.auxU, t.cam, t.camA);
    this.pass(enc, 'ccdYcc', this.auxU, t.camA, t.camB);
    this.pass(enc, 'dctRows', this.auxU, t.camB, t.camA);
    this.pass(enc, 'dctColsQuant', this.auxU, t.camA, t.camB);
    this.pass(enc, 'idctCols', this.auxU, t.camB, t.camA);
    this.pass(enc, 'idctRows', this.auxU, t.camA, t.camB);
    return [t.camB, this.dummy, this.dummy];
  }

  private finalPass(enc: GPUCommandEncoder, pipe: string, src: GPUTexture, aux: GPUTexture[], target: GPUTextureView): void {
    const bg = this.device.createBindGroup({
      layout: this.finalLayout,
      entries: [
        { binding: 0, resource: { buffer: this.finalU } },
        { binding: 1, resource: this.sampler },
        { binding: 2, resource: src.createView() },
        { binding: 3, resource: aux[0].createView() },
        { binding: 4, resource: aux[1].createView() },
        { binding: 5, resource: aux[2].createView() },
      ],
    });
    const rp = enc.beginRenderPass({ colorAttachments: [{ view: target, loadOp: 'clear', storeOp: 'store', clearValue: [0, 0, 0, 1] }] });
    rp.setPipeline(this.pipes[pipe]);
    rp.setBindGroup(0, bg);
    rp.draw(3);
    rp.end();
  }

  /** Tamaño de salida a resolución completa (cambia en la instantánea por el marco). */
  outputSize(fx: EffectDef): [number, number] {
    const [W, H] = this.fullSize;
    const g = geometry(fx, W, H);
    return [g.outW, g.outH];
  }

  /**
   * Dibuja en un canvas. `src` es la fuente a la escala `scale`: para la vista previa y las
   * miniaturas cubre la imagen entera; para la lupa es un recorte que empieza en `srcOrigin`.
   */
  render(ctx: GPUCanvasContext, fx: EffectDef, p: Params, x: Extra, src: GPUTexture,
    scale: number, srcOrigin: [number, number] = [0, 0], outOrigin: [number, number] = [0, 0]): void {
    if (!this.full) return;
    const enc = this.device.createCommandEncoder();
    const aux = this.prepare(enc, fx, p, x);
    this.device.queue.writeBuffer(this.finalU, 0, this.uniforms(fx, p, x, { scale, srcOrigin, outOrigin }));
    this.finalPass(enc, 'finalCanvas', src, aux, ctx.getCurrentTexture().createView());
    this.device.queue.submit([enc.finish()]);
  }

  /** Región de fuente que necesita una zona de salida (a resolución completa), con margen. */
  sourceRegion(fx: EffectDef, ox: number, oy: number, w: number, h: number): [number, number, number, number] {
    const [W, H] = this.fullSize;
    const g = geometry(fx, W, H);
    const x0 = Math.max(0, Math.floor(ox - g.rect[0] + g.crop[0]) - MARGIN);
    const y0 = Math.max(0, Math.floor(oy - g.rect[1] + g.crop[1]) - MARGIN);
    const x1 = Math.min(W, Math.ceil(ox + w - g.rect[0] + g.crop[0]) + MARGIN);
    const y1 = Math.min(H, Math.ceil(oy + h - g.rect[1] + g.crop[1]) + MARGIN);
    if (x1 <= x0 || y1 <= y0) return [0, 0, 1, 1];
    return [x0, y0, x1 - x0, y1 - y0];
  }

  /** Procesa la imagen completa por mosaicos y la codifica como JPEG, PNG o WebP. */
  async export(fx: EffectDef, p: Params, x: Extra, type: string, quality: number, onProgress: (f: number) => void): Promise<Blob> {
    const full = this.full;
    if (!full) throw new Error('No hay imagen cargada.');
    const [OW, OH] = this.outputSize(fx);
    const T = Math.min(TILE, this.maxDim - 2 * MARGIN);
    const out = new OffscreenCanvas(OW, OH);
    const ctx2d = out.getContext('2d');
    if (!ctx2d) throw new Error('No se pudo crear el lienzo de exportación.');

    const S = T + 2 * MARGIN;
    const srcTex = this.device.createTexture({
      size: [S, S], format: 'rgba8unorm-srgb',
      usage: GPUTextureUsage.TEXTURE_BINDING | GPUTextureUsage.COPY_DST | GPUTextureUsage.RENDER_ATTACHMENT,
    });
    const outTex = this.device.createTexture({
      size: [T, T], format: 'rgba8unorm', usage: GPUTextureUsage.RENDER_ATTACHMENT | GPUTextureUsage.COPY_SRC,
    });
    const readBuf = this.device.createBuffer({ size: Math.ceil((T * 4) / 256) * 256 * T, usage: GPUBufferUsage.MAP_READ | GPUBufferUsage.COPY_DST });
    const xe: Extra = { ...x, split: 0 };

    try {
      // Los mapas auxiliares se calculan una vez para toda la imagen.
      const prepEnc = this.device.createCommandEncoder();
      const aux = this.prepare(prepEnc, fx, p, xe);
      this.device.queue.submit([prepEnc.finish()]);

      const cols = Math.ceil(OW / T), rows = Math.ceil(OH / T);
      let done = 0;
      for (let ty = 0; ty < rows; ty++) {
        for (let tx = 0; tx < cols; tx++) {
          const ox = tx * T, oy = ty * T;
          const w = Math.min(T, OW - ox), h = Math.min(T, OH - oy);
          const [sx, sy, sw, sh] = this.sourceRegion(fx, ox, oy, w, h);
          const crop = await createImageBitmap(full, sx, sy, sw, sh);
          this.device.queue.copyExternalImageToTexture({ source: crop }, { texture: srcTex }, [sw, sh]);
          crop.close();

          this.device.queue.writeBuffer(this.finalU, 0, this.uniforms(fx, p, xe, { scale: 1, srcOrigin: [sx, sy], outOrigin: [ox, oy] }));
          const enc = this.device.createCommandEncoder();
          this.finalPass(enc, 'finalExport', srcTex, aux, outTex.createView());
          const bpr = Math.ceil((w * 4) / 256) * 256;
          enc.copyTextureToBuffer({ texture: outTex }, { buffer: readBuf, bytesPerRow: bpr }, [w, h]);
          this.device.queue.submit([enc.finish()]);

          await readBuf.mapAsync(GPUMapMode.READ, 0, bpr * h);
          const m = new Uint8Array(readBuf.getMappedRange(0, bpr * h));
          const px = new Uint8ClampedArray(w * h * 4);
          for (let r = 0; r < h; r++) px.set(m.subarray(r * bpr, r * bpr + w * 4), r * w * 4);
          readBuf.unmap();
          ctx2d.putImageData(new ImageData(px, w, h), ox, oy);
          onProgress(++done / (cols * rows));
        }
      }
    } finally {
      srcTex.destroy();
      outTex.destroy();
      readBuf.destroy();
    }
    return out.convertToBlob({ type, quality });
  }
}
