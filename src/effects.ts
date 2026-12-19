/** Parámetros de un efecto. Cada efecto guarda los suyos, así cambiar de efecto no pierde ajustes. */
export interface Params {
  intensity: number;
  exposure: number;     // pasos (EV)
  temperature: number;  // -1 frío .. 1 cálido
  grain: number;
  grainSize: number;
  halation: number;
  bloom: number;
  vignette: number;
  softness: number;
  tone: number;         // años (instantánea) o virado sepia (blanco y negro)
  flash: number;
  bleed: number;        // sangrado de color (VHS)
  tracking: number;
  noise: number;
  sharpen: number;
  quality: number;      // calidad JPEG de la cámara (CCD)
  aberration: number;
  chemistry: number;    // revelado disparejo (instantánea)
  showDate: number;     // 0 o 1
}

export type ParamKey = keyof Params;

export interface SliderDef {
  key: ParamKey;
  label: string;
  min: number;
  max: number;
  step: number;
  format?: (v: number) => string;
}

export interface EffectDef {
  id: number;
  name: string;
  family: string;
  description: string;
  sliders: SliderDef[];
  defaults: Partial<Params>;
  hasDate: boolean;
  /** Mapas auxiliares que necesita el efecto. */
  aux: 'film' | 'vhs' | 'ccd';
  /** Instantánea: recorte cuadrado con marco de papel. */
  instantFrame?: boolean;
}

const pct = (v: number) => `${Math.round(v * 100)} %`;
const ev = (v: number) => `${v > 0 ? '+' : ''}${v.toFixed(2)} EV`;
const temp = (v: number) => (Math.abs(v) < 0.005 ? 'neutra' : v > 0 ? `cálida ${pct(v)}` : `fría ${pct(-v)}`);

const S = {
  intensity: { key: 'intensity', label: 'Intensidad', min: 0, max: 1, step: 0.01, format: pct },
  exposure: { key: 'exposure', label: 'Exposición', min: -2, max: 2, step: 0.05, format: ev },
  temperature: { key: 'temperature', label: 'Temperatura', min: -1, max: 1, step: 0.01, format: temp },
  grain: { key: 'grain', label: 'Grano', min: 0, max: 2, step: 0.01, format: pct },
  grainSize: { key: 'grainSize', label: 'Tamaño del grano', min: 0.5, max: 2.5, step: 0.01, format: (v) => `${v.toFixed(2)}×` },
  halation: { key: 'halation', label: 'Halación', min: 0, max: 2, step: 0.01, format: pct },
  bloom: { key: 'bloom', label: 'Brillo difuso', min: 0, max: 2, step: 0.01, format: pct },
  vignette: { key: 'vignette', label: 'Viñeta', min: 0, max: 1.5, step: 0.01, format: pct },
  softness: { key: 'softness', label: 'Lente blando', min: 0, max: 1, step: 0.01, format: pct },
  age: { key: 'tone', label: 'Años', min: 0, max: 1, step: 0.01, format: pct },
  sepia: { key: 'tone', label: 'Virado sepia', min: 0, max: 1, step: 0.01, format: pct },
  flash: { key: 'flash', label: 'Flash', min: 0, max: 1, step: 0.01, format: pct },
  bleed: { key: 'bleed', label: 'Sangrado de color', min: 0, max: 2, step: 0.01, format: pct },
  tracking: { key: 'tracking', label: 'Falla de tracking', min: 0, max: 1, step: 0.01, format: pct },
  tapeNoise: { key: 'noise', label: 'Ruido de cinta', min: 0, max: 2, step: 0.01, format: pct },
  sensorNoise: { key: 'noise', label: 'Ruido del sensor', min: 0, max: 2, step: 0.01, format: pct },
  edge: { key: 'sharpen', label: 'Realce de bordes', min: 0, max: 2, step: 0.01, format: pct },
  sharpen: { key: 'sharpen', label: 'Nitidez de la cámara', min: 0, max: 2, step: 0.01, format: pct },
  quality: { key: 'quality', label: 'Calidad JPEG', min: 10, max: 95, step: 1, format: (v) => `${Math.round(v)}` },
  aberration: { key: 'aberration', label: 'Aberración cromática', min: 0, max: 2, step: 0.01, format: pct },
  chemistry: { key: 'chemistry', label: 'Revelado disparejo', min: 0, max: 1, step: 0.01, format: pct },
} satisfies Record<string, SliderDef>;

export const BASE: Params = {
  intensity: 1, exposure: 0, temperature: 0, grain: 1, grainSize: 1, halation: 1, bloom: 0.6,
  vignette: 0.4, softness: 0, tone: 0, flash: 0, bleed: 1, tracking: 0.4, noise: 1, sharpen: 1,
  quality: 70, aberration: 0, chemistry: 0.5, showDate: 1,
};

export const EFFECTS: EffectDef[] = [
  {
    id: 0, name: 'Retrato 400', family: 'Película',
    description: 'Negativo color de sensibilidad 400: contraste suave, piel cálida, grano fino y halación en las luces.',
    sliders: [S.intensity, S.exposure, S.temperature, S.grain, S.grainSize, S.halation, S.bloom, S.vignette],
    defaults: {}, hasDate: false, aux: 'film',
  },
  {
    id: 1, name: 'Plata 400', family: 'Película',
    description: 'Blanco y negro clásico de sensibilidad 400: tonos profundos, grano de plata visible y virado opcional.',
    sliders: [S.intensity, S.exposure, S.grain, S.grainSize, S.halation, S.vignette, S.sepia],
    defaults: { grain: 1, grainSize: 1.1, halation: 0.4, bloom: 0.3, vignette: 0.45 }, hasDate: false, aux: 'film',
  },
  {
    id: 2, name: 'Instantánea', family: 'Instantánea',
    description: 'Foto instantánea cuadrada con marco de papel: química suave, negros levantados, luces cremosas y bordes irregulares.',
    sliders: [S.intensity, S.exposure, S.temperature, S.softness, S.chemistry, S.age, S.grain, S.vignette],
    defaults: { softness: 0.4, chemistry: 0.5, tone: 0.15, grain: 0.6, vignette: 0.35, halation: 0.5, bloom: 0.8, temperature: 0.1 },
    hasDate: false, aux: 'film', instantFrame: true,
  },
  {
    id: 3, name: 'VHS', family: 'Video',
    description: 'Cinta de video casera: poca resolución, color corrido, realce de bordes, ruido de cinta y falla de tracking.',
    sliders: [S.intensity, S.exposure, S.bleed, S.tapeNoise, S.tracking, S.edge],
    defaults: { noise: 1, tracking: 0.4, bleed: 1, sharpen: 1 }, hasDate: true, aux: 'vhs',
  },
  {
    id: 4, name: 'Desechable', family: 'Cámaras',
    description: 'Cámara desechable con flash: lente de plástico, esquinas blandas, aberración, película de consumo y fecha naranja.',
    sliders: [S.intensity, S.exposure, S.flash, S.grain, S.halation, S.vignette, S.softness, S.aberration],
    defaults: { flash: 0.45, grain: 1.1, grainSize: 1.3, halation: 0.9, vignette: 0.6, softness: 0.6, aberration: 1, bloom: 0.5 },
    hasDate: true, aux: 'film',
  },
  {
    id: 5, name: 'CCD 2000', family: 'Cámaras',
    description: 'Compacta digital de los 2000: sensor pequeño con ruido de color, nitidez exagerada, luces quemadas y compresión JPEG.',
    sliders: [S.intensity, S.exposure, S.temperature, S.sensorNoise, S.sharpen, S.quality, S.vignette],
    defaults: { noise: 0.9, sharpen: 1, quality: 70, temperature: -0.1, vignette: 0.3, showDate: 0 },
    hasDate: true, aux: 'ccd',
  },
];

export function defaultsFor(fx: EffectDef): Params {
  return { ...BASE, ...fx.defaults };
}

/** Geometría de salida (tamaño completo): tamaño del resultado y dónde va la foto. */
export interface Geometry {
  outW: number;
  outH: number;
  rect: [number, number, number, number];  // área de la foto en la salida
  crop: [number, number];                   // píxel de fuente en la esquina del área
}

export function geometry(fx: EffectDef, W: number, H: number): Geometry {
  if (fx.instantFrame) {
    // Proporciones de una instantánea cuadrada: foto de 79 x 79 en un marco de 88 x 107.
    const side = Math.min(W, H);
    const s = side / 79;
    const left = Math.round(4.5 * s);
    const top = Math.round(6.5 * s);
    return {
      outW: side + 2 * left,
      outH: Math.round(107 * s),
      rect: [left, top, side, side],
      crop: [Math.floor((W - side) / 2), Math.floor((H - side) / 2)],
    };
  }
  return { outW: W, outH: H, rect: [0, 0, W, H], crop: [0, 0] };
}
