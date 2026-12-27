// Motor de mentira para revisar la página en un navegador sin tarjeta gráfica (?prueba).
import { BaseEngine, type Extra, type Source } from './backend';
import { geometry, type EffectDef, type Params } from './effects';

interface Src extends Source { c: HTMLCanvasElement }

export class FakeEngine extends BaseEngine {
  readonly kind = 'webgl2' as const;
  readonly maxDim = 8192;
  async setImage(full: ImageBitmap) { this.full = full; }
  clearImage() { this.full = null; }
  makeSource(b: ImageBitmap): Source {
    const c = document.createElement('canvas');
    c.width = b.width; c.height = b.height;
    c.getContext('2d')!.drawImage(b, 0, 0);
    return { width: b.width, height: b.height, c } as Src;
  }
  freeSource() {}
  attach(canvas: HTMLCanvasElement) { return canvas.getContext('2d'); }
  render(t: unknown, fx: EffectDef, p: Params, x: Extra, s: Source, scale: number, so: [number, number] = [0, 0], oo: [number, number] = [0, 0]) {
    const ctx = t as CanvasRenderingContext2D;
    const [W, H] = this.fullSize;
    const g = geometry(fx, W, H, p);
    const { width: w, height: h } = ctx.canvas;
    const paint = (f: string) => {
      ctx.filter = 'none'; ctx.fillStyle = '#eee'; ctx.fillRect(0, 0, w, h);
      ctx.save(); ctx.beginPath();
      ctx.rect(g.rect[0] * scale - oo[0], g.rect[1] * scale - oo[1], g.rect[2] * scale, g.rect[3] * scale); ctx.clip();
      ctx.filter = f;
      ctx.drawImage((s as Src).c, (g.rect[0] - g.crop[0]) * scale + so[0] - oo[0], (g.rect[1] - g.crop[1]) * scale + so[1] - oo[1]);
      ctx.restore();
    };
    paint(`sepia(${0.3 + 0.7 * p.intensity}) hue-rotate(${(fx.id * 40 + (x.time ?? 0) * 90) % 360}deg)`);
    if (x.split > 0) { ctx.save(); ctx.beginPath(); ctx.rect(0, 0, w * x.split, h); ctx.clip(); paint('none'); ctx.restore(); ctx.fillStyle = '#fff'; ctx.fillRect(w * x.split - 1, 0, 2, h); }
  }
  async export(fx: EffectDef, p: Params, x: Extra, type: string, quality: number, onProgress: (f: number) => void) {
    const [OW, OH] = this.outputSize(fx, p);
    const c = document.createElement('canvas'); c.width = OW; c.height = OH;
    this.render(c.getContext('2d'), fx, p, x, this.makeSource(this.full!), 1);
    onProgress(1);
    return new Promise<Blob>((r) => c.toBlob((b) => r(b!), type, quality));
  }
  onError() {}
  async finish() {}
}
