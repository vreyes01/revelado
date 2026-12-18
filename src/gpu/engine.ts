import commonWgsl from './common.wgsl?raw';
import glowWgsl from './glow.wgsl?raw';
import filmWgsl from './film.wgsl?raw';

export interface FilmParams {
  intensity: number;   // 0..1
  exposure: number;    // pasos de exposición, -2..2
  temperature: number; // -1..1
  grain: number;       // 0..2
  grainSize: number;   // 0.5..2
  halation: number;    // 0..2
  bloom: number;       // 0..2
  vignette: number;    // 0..1.5
  seed: number;
  split: number;       // 0..1 (0 = sin comparación)
}

/** Región que se dibuja: origen y tamaño total en la escala del render. */
interface RenderRegion {
  originX: number;
  originY: number;
  dimsW: number;
  dimsH: number;
}

const GLOW_HAL_LONG = 1024;
const GLOW_BLOOM_LONG = 256;
const HAL_SIGMA_FRAME = 0.0045;   // radio de la halación, en fracción del lado largo
const BLOOM_SIGMA_FRAME = 0.025;
const TILE = 2048;

function fit(w: number, h: number, long: number): [number, number] {
  const s = Math.min(1, long / Math.max(w, h));
  return [Math.max(1, Math.round(w * s)), Math.max(1, Math.round(h * s))];
}

export class Engine {
  readonly device: GPUDevice;
  readonly canvasFormat: GPUTextureFormat;
  readonly maxDim: number;
  private sampler: GPUSampler;
  private thresholdPipe: GPURenderPipeline;
  private blurPipe: GPURenderPipeline;
  private filmPipeCanvas: GPURenderPipeline;
  private filmPipeExport: GPURenderPipeline;
  private filmUniform: GPUBuffer;
  private glowUniforms: GPUBuffer[];

  private full: ImageBitmap | null = null;
  private halA: GPUTexture | null = null;
  private halB: GPUTexture | null = null;
  private bloomA: GPUTexture | null = null;
  private bloomB: GPUTexture | null = null;
  private smallTex: GPUTexture | null = null;
  private glowExposure = NaN;

  private constructor(device: GPUDevice, canvasFormat: GPUTextureFormat) {
    this.device = device;
    this.canvasFormat = canvasFormat;
    this.maxDim = device.limits.maxTextureDimension2D;
    this.sampler = device.createSampler({ magFilter: 'linear', minFilter: 'linear', addressModeU: 'clamp-to-edge', addressModeV: 'clamp-to-edge' });

    const glowModule = device.createShaderModule({ label: 'glow', code: commonWgsl + glowWgsl });
    const filmModule = device.createShaderModule({ label: 'film', code: commonWgsl + filmWgsl });

    const mk = (module: GPUShaderModule, entry: string, format: GPUTextureFormat, label: string) =>
      device.createRenderPipeline({
        label,
        layout: 'auto',
        vertex: { module, entryPoint: 'vs' },
        fragment: { module, entryPoint: entry, targets: [{ format }] },
        primitive: { topology: 'triangle-list' },
      });

    this.thresholdPipe = mk(glowModule, 'threshold', 'rgba16float', 'umbral');
    this.blurPipe = mk(glowModule, 'blur', 'rgba16float', 'desenfoque');
    this.filmPipeCanvas = mk(filmModule, 'fs', canvasFormat, 'pelicula-pantalla');
    this.filmPipeExport = mk(filmModule, 'fs', 'rgba8unorm', 'pelicula-exportar');

    this.filmUniform = device.createBuffer({ size: 64, usage: GPUBufferUsage.UNIFORM | GPUBufferUsage.COPY_DST });
    this.glowUniforms = Array.from({ length: 6 }, () =>
      device.createBuffer({ size: 32, usage: GPUBufferUsage.UNIFORM | GPUBufferUsage.COPY_DST }));
  }

  /** Devuelve el motor, o un texto que explica por qué no hay WebGPU. */
  static async create(): Promise<Engine | string> {
    if (!('gpu' in navigator) || !navigator.gpu) {
      return 'Este navegador no tiene WebGPU. Prueba con Chrome o Edge actualizados, Safari 26 o Firefox en Windows.';
    }
    const adapter = await navigator.gpu.requestAdapter({ powerPreference: 'high-performance' });
    if (!adapter) return 'WebGPU está disponible, pero no se encontró una tarjeta gráfica compatible.';
    // Pedimos el tamaño de textura más grande que permita la tarjeta (a menudo 16384).
    const device = await adapter.requestDevice({
      requiredLimits: { maxTextureDimension2D: adapter.limits.maxTextureDimension2D },
    });
    return new Engine(device, navigator.gpu.getPreferredCanvasFormat());
  }

  get fullSize(): [number, number] {
    return this.full ? [this.full.width, this.full.height] : [0, 0];
  }

  /** Sube una textura sRGB desde un bitmap (la GPU la lee como luz lineal). */
  uploadSrgb(bitmap: ImageBitmap): GPUTexture {
    const tex = this.device.createTexture({
      size: [bitmap.width, bitmap.height],
      format: 'rgba8unorm-srgb',
      usage: GPUTextureUsage.TEXTURE_BINDING | GPUTextureUsage.COPY_DST | GPUTextureUsage.RENDER_ATTACHMENT,
    });
    this.device.queue.copyExternalImageToTexture({ source: bitmap }, { texture: tex }, [bitmap.width, bitmap.height]);
    return tex;
  }

  async setImage(full: ImageBitmap): Promise<void> {
    this.full = full;
    for (const t of [this.halA, this.halB, this.bloomA, this.bloomB, this.smallTex]) t?.destroy();
    const [sw, sh] = fit(full.width, full.height, GLOW_HAL_LONG);
    const small = await createImageBitmap(full, { resizeWidth: sw, resizeHeight: sh, resizeQuality: 'high' });
    this.smallTex = this.uploadSrgb(small);
    small.close();
    const rt = (w: number, h: number) => this.device.createTexture({
      size: [w, h], format: 'rgba16float',
      usage: GPUTextureUsage.TEXTURE_BINDING | GPUTextureUsage.RENDER_ATTACHMENT,
    });
    this.halA = rt(sw, sh);
    this.halB = rt(sw, sh);
    const [bw, bh] = fit(full.width, full.height, GLOW_BLOOM_LONG);
    this.bloomA = rt(bw, bh);
    this.bloomB = rt(bw, bh);
    this.glowExposure = NaN;
  }

  /** Calcula los mapas de halación y difusión (solo cuando cambia la exposición). */
  private updateGlow(exposure: number, enc: GPUCommandEncoder): void {
    if (exposure === this.glowExposure || !this.smallTex || !this.halA || !this.halB || !this.bloomA || !this.bloomB) return;
    this.glowExposure = exposure;
    const halLong = Math.max(this.halA.width, this.halA.height);
    const bloomLong = Math.max(this.bloomA.width, this.bloomA.height);
    const passes: Array<[GPURenderPipeline, GPUTexture, GPUTexture, number[]]> = [
      [this.thresholdPipe, this.smallTex, this.halA, [0, 0, 0, 0.7, exposure, 0]],
      [this.blurPipe, this.halA, this.halB, [1, 0, HAL_SIGMA_FRAME * halLong, 0, 0, 0]],
      [this.blurPipe, this.halB, this.halA, [0, 1, HAL_SIGMA_FRAME * halLong, 0, 0, 0]],
      [this.thresholdPipe, this.smallTex, this.bloomA, [0, 0, 0, 0.75, exposure, 1]],
      [this.blurPipe, this.bloomA, this.bloomB, [1, 0, BLOOM_SIGMA_FRAME * bloomLong, 0, 0, 0]],
      [this.blurPipe, this.bloomB, this.bloomA, [0, 1, BLOOM_SIGMA_FRAME * bloomLong, 0, 0, 0]],
    ];
    passes.forEach(([pipe, input, output, p], i) => {
      const ub = this.glowUniforms[i];
      this.device.queue.writeBuffer(ub, 0, new Float32Array([output.width, output.height, ...p]));
      const bg = this.device.createBindGroup({
        layout: pipe.getBindGroupLayout(0),
        entries: pipe === this.thresholdPipe
          ? [{ binding: 0, resource: { buffer: ub } }, { binding: 1, resource: this.sampler }, { binding: 2, resource: input.createView() }]
          : [{ binding: 0, resource: { buffer: ub } }, { binding: 2, resource: input.createView() }],
      });
      const pass = enc.beginRenderPass({
        colorAttachments: [{ view: output.createView(), loadOp: 'clear', storeOp: 'store', clearValue: [0, 0, 0, 1] }],
      });
      pass.setPipeline(pipe);
      pass.setBindGroup(0, bg);
      pass.draw(3);
      pass.end();
    });
  }

  private writeFilmUniform(p: FilmParams, r: RenderRegion): void {
    const pxFrame = 1 / Math.max(r.dimsW, r.dimsH);
    this.device.queue.writeBuffer(this.filmUniform, 0, new Float32Array([
      r.originX, r.originY, r.dimsW, r.dimsH,
      pxFrame, p.seed, p.intensity, p.split,
      Math.pow(2, p.exposure), p.temperature, p.grain, p.grainSize,
      p.halation, p.bloom, p.vignette, 0,
    ]));
  }

  private filmPass(enc: GPUCommandEncoder, pipe: GPURenderPipeline, src: GPUTexture, target: GPUTextureView): void {
    const bg = this.device.createBindGroup({
      layout: pipe.getBindGroupLayout(0),
      entries: [
        { binding: 0, resource: { buffer: this.filmUniform } },
        { binding: 1, resource: this.sampler },
        { binding: 2, resource: src.createView() },
        { binding: 3, resource: this.halA!.createView() },
        { binding: 4, resource: this.bloomA!.createView() },
      ],
    });
    const pass = enc.beginRenderPass({
      colorAttachments: [{ view: target, loadOp: 'clear', storeOp: 'store', clearValue: [0, 0, 0, 1] }],
    });
    pass.setPipeline(pipe);
    pass.setBindGroup(0, bg);
    pass.draw(3);
    pass.end();
  }

  /**
   * Dibuja en el canvas. `src` cubre exactamente el canvas; `region` dice qué parte
   * de la imagen es y a qué escala (vista reducida o lupa al 100 %).
   */
  render(ctx: GPUCanvasContext, src: GPUTexture, p: FilmParams, region: RenderRegion): void {
    if (!this.halA) return;
    const enc = this.device.createCommandEncoder();
    this.updateGlow(p.exposure, enc);
    this.writeFilmUniform(p, region);
    this.filmPass(enc, this.filmPipeCanvas, src, ctx.getCurrentTexture().createView());
    this.device.queue.submit([enc.finish()]);
  }

  /** Procesa la imagen completa por mosaicos y la codifica como JPEG, PNG o WebP. */
  async export(p: FilmParams, type: string, quality: number, onProgress: (f: number) => void): Promise<Blob> {
    const full = this.full;
    if (!full || !this.halA) throw new Error('No hay imagen cargada.');
    const W = full.width, H = full.height;
    const T = Math.min(TILE, this.maxDim);
    const out = new OffscreenCanvas(W, H);
    const ctx2d = out.getContext('2d');
    if (!ctx2d) throw new Error('No se pudo crear el lienzo de exportación.');

    const srcTex = this.device.createTexture({
      size: [T, T], format: 'rgba8unorm-srgb',
      usage: GPUTextureUsage.TEXTURE_BINDING | GPUTextureUsage.COPY_DST | GPUTextureUsage.RENDER_ATTACHMENT,
    });
    const outTex = this.device.createTexture({
      size: [T, T], format: 'rgba8unorm',
      usage: GPUTextureUsage.RENDER_ATTACHMENT | GPUTextureUsage.COPY_SRC,
    });
    const maxBpr = Math.ceil((T * 4) / 256) * 256;
    const readBuf = this.device.createBuffer({ size: maxBpr * T, usage: GPUBufferUsage.MAP_READ | GPUBufferUsage.COPY_DST });
    const exportParams = { ...p, split: 0 };

    try {
      const cols = Math.ceil(W / T), rows = Math.ceil(H / T);
      let done = 0;
      for (let ty = 0; ty < rows; ty++) {
        for (let tx = 0; tx < cols; tx++) {
          const x = tx * T, y = ty * T;
          const w = Math.min(T, W - x), h = Math.min(T, H - y);
          const crop = await createImageBitmap(full, x, y, w, h);
          this.device.queue.copyExternalImageToTexture({ source: crop }, { texture: srcTex }, [w, h]);
          crop.close();

          const enc = this.device.createCommandEncoder();
          this.updateGlow(p.exposure, enc);
          this.writeFilmUniform(exportParams, { originX: x, originY: y, dimsW: W, dimsH: H });
          this.filmPass(enc, this.filmPipeExport, srcTex, outTex.createView());
          const bpr = Math.ceil((w * 4) / 256) * 256;
          enc.copyTextureToBuffer({ texture: outTex }, { buffer: readBuf, bytesPerRow: bpr }, [w, h]);
          this.device.queue.submit([enc.finish()]);

          await readBuf.mapAsync(GPUMapMode.READ, 0, bpr * h);
          const src = new Uint8Array(readBuf.getMappedRange(0, bpr * h));
          const px = new Uint8ClampedArray(w * h * 4);
          for (let r = 0; r < h; r++) px.set(src.subarray(r * bpr, r * bpr + w * 4), r * w * 4);
          readBuf.unmap();
          ctx2d.putImageData(new ImageData(px, w, h), x, y);

          done++;
          onProgress(done / (cols * rows));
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
