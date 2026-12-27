import commonGlsl from './common.glsl?raw';
import uniformsGlsl from './uniforms.glsl?raw';
import textGlsl from './text.glsl?raw';
import glowGlsl from './glow.glsl?raw';
import vhsGlsl from './vhs.glsl?raw';
import ccdGlsl from './ccd.glsl?raw';
import finalGlsl from './final.glsl?raw';
import { type EffectDef, type Params } from '../effects';
import {
  BaseEngine, type Extra, type Source, fit, camSize, videoSize,
  SMALL_LONG, BLOOM_LONG, HAL_SIGMA, BLOOM_SIGMA, SOFT_SIGMA, STREAK_LEN,
} from '../backend';

/**
 * Motor de respaldo con WebGL2, para navegadores o equipos sin WebGPU.
 * Usa los mismos efectos y el mismo orden de pases que el motor WebGPU.
 * Dibuja directo en el canvas principal; las miniaturas se leen de un búfer y se copian
 * a sus canvas 2D, que son pequeños.
 */

interface GLTex extends Source {
  tex: WebGLTexture;
  fbo: WebGLFramebuffer | null;
}

const VERT = `#version 300 es
void main() {
  vec2 p = vec2(gl_VertexID == 1 ? 3.0 : -1.0, gl_VertexID == 2 ? 3.0 : -1.0);
  gl_Position = vec4(p, 0.0, 1.0);
}`;

const HEADER = `#version 300 es
precision highp float;
precision highp int;
precision highp sampler2D;
out vec4 fragOut;
`;

const U_FIELDS = ['a', 'imgRect', 'b', 'c', 'd', 'e', 'f', 'g', 'date', 'h', 'k', 'm', 'n', 'o', 'q', 't'];

export class GLEngine extends BaseEngine {
  readonly kind = 'webgl2' as const;
  readonly maxDim: number;
  private gl: WebGL2RenderingContext;
  private canvas: HTMLCanvasElement;
  private progs: Record<string, WebGLProgram> = {};
  private tex: Record<string, GLTex> = {};
  private finalSrc: string;
  private dummy: GLTex;
  private thumbOut: GLTex | null = null;
  private locs = new Map<WebGLProgram, Map<string, WebGLUniformLocation | null>>();
  private cacheKey = '';
  private cacheAux: GLTex[] = [];

  private constructor(canvas: HTMLCanvasElement, gl: WebGL2RenderingContext) {
    super();
    this.canvas = canvas;
    this.gl = gl;
    this.maxDim = gl.getParameter(gl.MAX_TEXTURE_SIZE) as number;
    const mods: Record<string, string> = {
      glow: commonGlsl + glowGlsl,
      vhs: commonGlsl + uniformsGlsl + textGlsl + vhsGlsl,
      ccd: commonGlsl + uniformsGlsl + textGlsl + ccdGlsl,
      final: commonGlsl + uniformsGlsl + textGlsl + finalGlsl,
    };
    const entries: Array<[string, string, string]> = [
      ['threshold', 'glow', 'threshold'], ['blur', 'glow', 'blur'], ['copy', 'glow', 'copyPass'], ['streak', 'glow', 'streak'],
      ['vhsPrep', 'vhs', 'vhsPrep'], ['vhsLine', 'vhs', 'vhsLine'],
      ['ccdSensor', 'ccd', 'ccdSensor'], ['ccdYcc', 'ccd', 'ccdYcc'], ['dctRows', 'ccd', 'dctRows'],
      ['dctColsQuant', 'ccd', 'dctColsQuant'], ['idctCols', 'ccd', 'idctCols'], ['idctRows', 'ccd', 'idctRows'],
    ];
    for (const [name, mod, fn] of entries) {
      this.progs[name] = this.program(name, mods[mod] + `\nvoid main() { fragOut = ${fn}(vec4(gl_FragCoord.xy, 0.0, 1.0)); }\n`);
    }
    // El pase final puede dibujar directo al canvas, cuyo origen está abajo: se invierte y.
    this.finalSrc = mods.final +
      '\nuniform vec2 flipY;\nvoid main() { vec4 pos = vec4(gl_FragCoord.xy, 0.0, 1.0); if (flipY.x > 0.5) pos.y = flipY.y - pos.y; fragOut = finalPass(pos); }\n';
    this.dummy = this.makeTex(1, 1, gl.RGBA16F, gl.RGBA, gl.HALF_FLOAT, false);
    // Si el navegador dibuja sin la tarjeta (SwiftShader u otro software), todo va mucho más lento.
    const dbg = gl.getExtension('WEBGL_debug_renderer_info');
    this.renderer = String(dbg ? gl.getParameter(dbg.UNMASKED_RENDERER_WEBGL) : gl.getParameter(gl.RENDERER));
    this.software = /swiftshader|llvmpipe|softpipe|software|basic render/i.test(this.renderer);
  }

  /** Devuelve el motor, o un texto que explica por qué no hay WebGL2. Dibuja en `canvas`. */
  static create(canvas: HTMLCanvasElement): GLEngine | string {
    // Primero se prueba en un canvas aparte, para no amarrar el canvas visible si no sirve.
    const probe = document.createElement('canvas').getContext('webgl2');
    if (!probe) return 'Este navegador no tiene WebGPU ni WebGL2, así que no puede usar la tarjeta gráfica.';
    if (!probe.getExtension('EXT_color_buffer_float') && !probe.getExtension('EXT_color_buffer_half_float')) {
      return 'La tarjeta gráfica no permite las texturas de 16 bits que necesitan los efectos.';
    }
    probe.getExtension('WEBGL_lose_context')?.loseContext();
    const gl = canvas.getContext('webgl2', { alpha: false, antialias: false, premultipliedAlpha: false, preserveDrawingBuffer: false, powerPreference: 'high-performance' });
    if (!gl) return 'Este navegador no tiene WebGPU ni WebGL2, así que no puede usar la tarjeta gráfica.';
    if (!gl.getExtension('EXT_color_buffer_float') && !gl.getExtension('EXT_color_buffer_half_float')) {
      return 'La tarjeta gráfica no permite las texturas de 16 bits que necesitan los efectos.';
    }
    try {
      return new GLEngine(canvas, gl);
    } catch (e) {
      return `No se pudieron preparar los efectos en WebGL2: ${(e as Error).message}`;
    }
  }

  private program(label: string, fragSrc: string): WebGLProgram {
    const gl = this.gl;
    const sh = (type: number, src: string) => {
      const s = gl.createShader(type)!;
      gl.shaderSource(s, src);
      gl.compileShader(s);
      if (!gl.getShaderParameter(s, gl.COMPILE_STATUS)) throw new Error(`${label}: ${gl.getShaderInfoLog(s)}`);
      return s;
    };
    const prog = gl.createProgram()!;
    gl.attachShader(prog, sh(gl.VERTEX_SHADER, VERT));
    gl.attachShader(prog, sh(gl.FRAGMENT_SHADER, HEADER + fragSrc));
    gl.linkProgram(prog);
    if (!gl.getProgramParameter(prog, gl.LINK_STATUS)) throw new Error(`${label}: ${gl.getProgramInfoLog(prog)}`);
    return prog;
  }

  /**
   * Pase final de un efecto. Cada efecto tiene su propio programa, con el número fijo: el
   * compilador descarta el código de los demás y la tarjeta trabaja mucho menos por píxel.
   * Se compila la primera vez que se usa.
   */
  private finalProg(fx: EffectDef): WebGLProgram {
    const name = `final${fx.id}`;
    return (this.progs[name] ??= this.program(name, `#define FX_ID ${fx.id}\n${this.finalSrc}`));
  }

  private makeTex(w: number, h: number, internal: number, format: number, type: number, withFbo = true): GLTex {
    const gl = this.gl;
    const tex = gl.createTexture()!;
    gl.bindTexture(gl.TEXTURE_2D, tex);
    gl.texImage2D(gl.TEXTURE_2D, 0, internal, w, h, 0, format, type, null);
    this.texParams();
    let fbo: WebGLFramebuffer | null = null;
    if (withFbo) {
      fbo = gl.createFramebuffer();
      gl.bindFramebuffer(gl.FRAMEBUFFER, fbo);
      gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, tex, 0);
      gl.bindFramebuffer(gl.FRAMEBUFFER, null);
    }
    return { tex, fbo, width: w, height: h };
  }

  private texParams() {
    const gl = this.gl;
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
  }

  private rt(w: number, h: number): GLTex {
    const gl = this.gl;
    return this.makeTex(w, h, gl.RGBA16F, gl.RGBA, gl.HALF_FLOAT);
  }

  private free(t: GLTex) {
    this.gl.deleteTexture(t.tex);
    if (t.fbo) this.gl.deleteFramebuffer(t.fbo);
  }

  /** Sube una imagen como textura sRGB (al leerla, la GPU entrega luz lineal). */
  makeSource(bitmap: ImageBitmap, size?: [number, number]): Source {
    const gl = this.gl;
    const [w, h] = size ?? [bitmap.width, bitmap.height];
    const tex = gl.createTexture()!;
    gl.bindTexture(gl.TEXTURE_2D, tex);
    gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL, false);
    gl.pixelStorei(gl.UNPACK_PREMULTIPLY_ALPHA_WEBGL, false);
    if (size) {
      gl.texImage2D(gl.TEXTURE_2D, 0, gl.SRGB8_ALPHA8, w, h, 0, gl.RGBA, gl.UNSIGNED_BYTE, null);
      gl.texSubImage2D(gl.TEXTURE_2D, 0, 0, 0, gl.RGBA, gl.UNSIGNED_BYTE, bitmap);
    } else {
      gl.texImage2D(gl.TEXTURE_2D, 0, gl.SRGB8_ALPHA8, gl.RGBA, gl.UNSIGNED_BYTE, bitmap);
    }
    this.texParams();
    const t: GLTex = { tex, fbo: null, width: w, height: h };
    return t;
  }

  freeSource(src: Source): void {
    this.free(src as GLTex);
  }

  /** El canvas principal dibuja directo; otro canvas (miniatura) recibe una copia 2D. */
  attach(canvas: HTMLCanvasElement): unknown {
    if (canvas === this.canvas) return { main: true };
    return canvas.getContext('2d');
  }

  finish(): Promise<void> {
    this.gl.finish();
    return Promise.resolve();
  }

  onError(cb: (msg: string) => void): void {
    this.canvas.addEventListener('webglcontextlost', () => cb('se perdió el contexto de la tarjeta gráfica'));
  }

  /** Ubicación de un uniform, guardada para no pedirla en cada cuadro. */
  private loc(prog: WebGLProgram, name: string): WebGLUniformLocation | null {
    let m = this.locs.get(prog);
    if (!m) { m = new Map(); this.locs.set(prog, m); }
    if (!m.has(name)) m.set(name, this.gl.getUniformLocation(prog, name));
    return m.get(name) ?? null;
  }

  clearImage(): void {
    this.full = null;
    this.cacheKey = '';
    for (const t of Object.values(this.tex)) this.free(t);
    this.tex = {};
  }

  async setImage(full: ImageBitmap): Promise<void> {
    this.full = full;
    this.cacheKey = '';
    for (const t of Object.values(this.tex)) this.free(t);
    this.tex = {};
    const W = full.width, H = full.height;
    const [sw, sh] = fit(W, H, SMALL_LONG);
    const small = await createImageBitmap(full, { resizeWidth: sw, resizeHeight: sh, resizeQuality: 'high' });
    this.tex.small = this.makeSource(small) as GLTex;
    small.close();
    this.tex.halA = this.rt(sw, sh); this.tex.halB = this.rt(sw, sh);
    this.tex.softA = this.rt(sw, sh); this.tex.softB = this.rt(sw, sh);
    const [bw, bh] = fit(W, H, BLOOM_LONG);
    this.tex.bloomA = this.rt(bw, bh); this.tex.bloomB = this.rt(bw, bh);
    this.tex.streakA = this.rt(bw, bh); this.tex.streakB = this.rt(bw, bh);
    const [cw, ch] = camSize(W, H);
    const cam = await createImageBitmap(full, { resizeWidth: cw, resizeHeight: ch, resizeQuality: 'high' });
    this.tex.cam = this.makeSource(cam) as GLTex;
    cam.close();
    this.tex.camA = this.rt(cw, ch); this.tex.camB = this.rt(cw, ch);
    const [vw, vh] = videoSize(W, H);
    this.tex.vidA = this.rt(vw, vh); this.tex.vidB = this.rt(vw, vh);
  }

  private setU(prog: WebGLProgram, u: Float32Array) {
    const gl = this.gl;
    U_FIELDS.forEach((f, i) => {
      const loc = this.loc(prog, `u.${f}`);
      if (loc) gl.uniform4fv(loc, u.subarray(i * 4, i * 4 + 4));
    });
  }

  private bindTex(prog: WebGLProgram, name: string, unit: number, t: GLTex) {
    const gl = this.gl;
    gl.activeTexture(gl.TEXTURE0 + unit);
    gl.bindTexture(gl.TEXTURE_2D, t.tex);
    const loc = this.loc(prog, name);
    if (loc) gl.uniform1i(loc, unit);
  }

  private draw(target: GLTex | null, w: number, h: number) {
    const gl = this.gl;
    gl.bindFramebuffer(gl.FRAMEBUFFER, target ? target.fbo : null);
    gl.viewport(0, 0, w, h);
    gl.drawArrays(gl.TRIANGLES, 0, 3);
  }

  private glowPass(name: string, input: GLTex, output: GLTex, prm: number[]) {
    const gl = this.gl;
    const prog = this.progs[name];
    gl.useProgram(prog);
    gl.uniform4f(this.loc(prog, 'g0'), output.width, output.height, prm[0], prm[1]);
    gl.uniform4f(this.loc(prog, 'g1'), prm[2], prm[3], prm[4], prm[5]);
    this.bindTex(prog, 'src', 0, input);
    this.draw(output, output.width, output.height);
  }

  private auxPass(name: string, u: Float32Array, input: GLTex, output: GLTex) {
    const gl = this.gl;
    const prog = this.progs[name];
    gl.useProgram(prog);
    this.setU(prog, u);
    this.bindTex(prog, 'src', 0, input);
    this.draw(output, output.width, output.height);
  }

  /** Calcula los mapas auxiliares del efecto para la imagen entera. */
  private prepare(fx: EffectDef, p: Params, x: Extra): GLTex[] {
    const key = this.auxKey(fx, p, x);
    if (key === this.cacheKey) return this.cacheAux;
    this.cacheAux = this.computeAux(fx, p, x);
    this.cacheKey = key;
    return this.cacheAux;
  }

  private computeAux(fx: EffectDef, p: Params, x: Extra): GLTex[] {
    const t = this.tex;
    const expo = Math.pow(2, p.exposure);
    if (fx.aux === 'film' || fx.aux === 'cine') {
      const L = (tx: GLTex) => Math.max(tx.width, tx.height);
      this.glowPass('threshold', t.small, t.halA, [0, 0, 0, 0.7, expo, 0]);
      this.glowPass('blur', t.halA, t.halB, [1, 0, HAL_SIGMA * L(t.halA), 0, 0, 0]);
      this.glowPass('blur', t.halB, t.halA, [0, 1, HAL_SIGMA * L(t.halA), 0, 0, 0]);
      this.glowPass('threshold', t.small, t.bloomA, [0, 0, 0, 0.75, expo, 1]);
      this.glowPass('blur', t.bloomA, t.bloomB, [1, 0, BLOOM_SIGMA * L(t.bloomA), 0, 0, 0]);
      this.glowPass('blur', t.bloomB, t.bloomA, [0, 1, BLOOM_SIGMA * L(t.bloomA), 0, 0, 0]);
      this.glowPass('copy', t.small, t.softA, [0, 0, 0, 0, expo, 1]);
      this.glowPass('blur', t.softA, t.softB, [1, 0, SOFT_SIGMA * L(t.softA), 0, 0, 0]);
      this.glowPass('blur', t.softB, t.softA, [0, 1, SOFT_SIGMA * L(t.softA), 0, 0, 0]);
      if (fx.aux === 'cine') {
        this.glowPass('threshold', t.small, t.streakA, [0, 0, 0, 0.8, expo, 0]);
        this.glowPass('streak', t.streakA, t.streakB, [1, 0, STREAK_LEN * L(t.streakA), 0, 0, 0]);
        return [t.halA, t.bloomA, t.streakB];
      }
      return [t.halA, t.bloomA, t.softA];
    }
    const u = this.uniforms(fx, p, x, { scale: 1, srcOrigin: [0, 0], outOrigin: [0, 0] });
    if (fx.aux === 'vhs') {
      const [vw, vh] = videoSize(u[6], u[7]);
      if (t.vidA.width !== vw || t.vidA.height !== vh) {
        this.free(t.vidA); this.free(t.vidB);
        t.vidA = this.rt(vw, vh); t.vidB = this.rt(vw, vh);
      }
      u[2] = t.vidA.width; u[3] = t.vidA.height;
      this.auxPass('vhsPrep', u, t.small, t.vidA);
      this.auxPass('vhsLine', u, t.vidA, t.vidB);
      return [t.vidB, this.dummy, this.dummy];
    }
    u[2] = t.camA.width; u[3] = t.camA.height;
    this.auxPass('ccdSensor', u, t.cam, t.camA);
    this.auxPass('ccdYcc', u, t.camA, t.camB);
    this.auxPass('dctRows', u, t.camB, t.camA);
    this.auxPass('dctColsQuant', u, t.camA, t.camB);
    this.auxPass('idctCols', u, t.camB, t.camA);
    this.auxPass('idctRows', u, t.camA, t.camB);
    return [t.camB, this.dummy, this.dummy];
  }

  private finalPass(fx: EffectDef, u: Float32Array, src: GLTex, aux: GLTex[], target: GLTex | null, w: number, h: number) {
    const gl = this.gl;
    const prog = this.finalProg(fx);
    gl.useProgram(prog);
    this.setU(prog, u);
    gl.uniform2f(this.loc(prog, 'flipY'), target ? 0 : 1, h);
    this.bindTex(prog, 'src', 0, src);
    this.bindTex(prog, 'aux0', 1, aux[0]);
    this.bindTex(prog, 'aux1', 2, aux[1]);
    this.bindTex(prog, 'aux2', 3, aux[2]);
    this.draw(target, w, h);
  }

  render(target: unknown, fx: EffectDef, p: Params, x: Extra, src: Source,
    scale: number, srcOrigin: [number, number] = [0, 0], outOrigin: [number, number] = [0, 0]): void {
    if (!this.full) return;
    const gl = this.gl;
    const aux = this.prepare(fx, p, x);
    const u = this.uniforms(fx, p, x, { scale, srcOrigin, outOrigin });
    if ((target as { main?: boolean }).main) {
      this.finalPass(fx, u, src as GLTex, aux, null, this.canvas.width, this.canvas.height);
      return;
    }
    // Miniatura: se dibuja en un búfer y se copia a su canvas 2D.
    const ctx = target as CanvasRenderingContext2D;
    const w = ctx.canvas.width, h = ctx.canvas.height;
    if (!this.thumbOut || this.thumbOut.width < w || this.thumbOut.height < h) {
      if (this.thumbOut) this.free(this.thumbOut);
      this.thumbOut = this.makeTex(Math.max(w, 256), Math.max(h, 256), gl.RGBA8, gl.RGBA, gl.UNSIGNED_BYTE);
    }
    this.finalPass(fx, u, src as GLTex, aux, this.thumbOut, w, h);
    const px = new Uint8ClampedArray(w * h * 4);
    gl.bindFramebuffer(gl.FRAMEBUFFER, this.thumbOut.fbo);
    gl.readPixels(0, 0, w, h, gl.RGBA, gl.UNSIGNED_BYTE, px);
    gl.bindFramebuffer(gl.FRAMEBUFFER, null);
    ctx.putImageData(new ImageData(px, w, h), 0, 0);
  }

  async export(fx: EffectDef, p: Params, x: Extra, type: string, quality: number, onProgress: (f: number) => void): Promise<Blob> {
    const full = this.full;
    if (!full) throw new Error('No hay imagen cargada.');
    const gl = this.gl;
    const [OW, OH] = this.outputSize(fx, p);
    const { T, S, tiles } = this.plan(fx, p);
    const out = new OffscreenCanvas(OW, OH);
    const ctx2d = out.getContext('2d');
    if (!ctx2d) throw new Error('No se pudo crear el lienzo de exportación.');
    const outTex = this.makeTex(T, T, gl.RGBA8, gl.RGBA, gl.UNSIGNED_BYTE);
    const xe: Extra = { ...x, split: 0 };
    let srcTex: GLTex | null = null;
    try {
      const aux = this.prepare(fx, p, xe);
      let done = 0;
      for (const { ox, oy, w, h, src: [sx, sy, sw, sh] } of tiles) {
        const crop = await createImageBitmap(full, sx, sy, sw, sh);
        if (srcTex) this.free(srcTex);
        srcTex = this.makeSource(crop, [S, S]) as GLTex;
        crop.close();
        this.finalPass(fx, this.uniforms(fx, p, xe, { scale: 1, srcOrigin: [sx, sy], outOrigin: [ox, oy] }), srcTex, aux, outTex, w, h);
        const px = new Uint8ClampedArray(w * h * 4);
        gl.bindFramebuffer(gl.FRAMEBUFFER, outTex.fbo);
        gl.readPixels(0, 0, w, h, gl.RGBA, gl.UNSIGNED_BYTE, px);
        gl.bindFramebuffer(gl.FRAMEBUFFER, null);
        ctx2d.putImageData(new ImageData(px, w, h), ox, oy);
        onProgress(++done / tiles.length);
        await new Promise((r) => setTimeout(r, 0));
      }
    } finally {
      if (srcTex) this.free(srcTex);
      this.free(outTex);
    }
    return out.convertToBlob({ type, quality });
  }
}
