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
  tone: number;         // años (película color e instantánea) o virado sepia (blanco y negro)
  flash: number;
  bleed: number;        // sangrado de color (VHS)
  tracking: number;
  noise: number;
  sharpen: number;
  quality: number;      // calidad JPEG de la cámara (CCD)
  aberration: number;
  chemistry: number;    // revelado disparejo (instantánea)
  showDate: number;     // 0 o 1
  leak: number;         // fugas de luz
  dust: number;         // polvo y rayas del escaneo
  border: number;       // 0 o 1: borde de película de 35 mm con perforaciones
  composite: number;    // VHS: artefactos de señal compuesta (arcoíris y puntos)
  wear: number;         // VHS: cinta gastada
  generation: number;   // VHS: generaciones de copia (1 = original)
  osd: number;          // VHS: texto en pantalla (0 nada, 1 reproducción, 2 grabación)
  ratio43: number;      // VHS: recorte a 4:3
  crt: number;          // VHS: verlo en una tele de tubo (0 o 1)
  curvature: number;    // tele de tubo: curvatura de la pantalla
  scanlines: number;    // tele de tubo: líneas del barrido
  mask: number;         // tele de tubo: franjas de fósforo de colores
  crtGlow: number;      // tele de tubo: brillo del fósforo
  gate: number;         // Super 8: orillas de la ventanilla del proyector y un pelo
  dot: number;          // semitono: tamaño del punto
  inkColor: number;     // semitono: 0 solo tinta negra, 1 cuatro tintas
  misreg: number;       // semitono: planchas corridas
  dotGain: number;      // semitono: tinta que se corre en el papel (risografía: tinta despareja)
  palette: number;      // risografía: combinación de tintas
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
  id: number;           // número del efecto en los shaders (no cambia aunque cambie el orden)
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
  /** Película de 35 mm: puede llevar el borde con perforaciones. */
  canBorder?: boolean;
  /** Super 8: el borde es una tira de 8 mm con una perforación por cuadro. */
  super8?: boolean;
  /** Ferrotipo: el borde es la placa de metal con laca negra. */
  plate?: boolean;
  /** Foto impresa: puede llevar un margen de papel blanco. */
  printFrame?: boolean;
}

const pct = (v: number) => `${Math.round(v * 100)} %`;
const ev = (v: number) => `${v > 0 ? '+' : ''}${v.toFixed(2)} EV`;
const temp = (v: number) => (Math.abs(v) < 0.005 ? 'neutra' : v > 0 ? `cálida ${pct(v)}` : `fría ${pct(-v)}`);

/** Nombres de las combinaciones de tintas de la risografía (mismo orden que el shader). */
const RISO_PALETTES = ['rosa y azul', 'rojo y verde azulado', 'amarillo y azul', 'rosa, amarillo y azul', 'negro y rojo'];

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
  leak: { key: 'leak', label: 'Fugas de luz', min: 0, max: 1.5, step: 0.01, format: pct },
  dust: { key: 'dust', label: 'Polvo y rayas', min: 0, max: 1.5, step: 0.01, format: pct },
  composite: { key: 'composite', label: 'Señal compuesta', min: 0, max: 1, step: 0.01, format: pct },
  wear: { key: 'wear', label: 'Cinta gastada', min: 0, max: 1, step: 0.01, format: pct },
  curvature: { key: 'curvature', label: 'Curvatura', min: 0, max: 1, step: 0.01, format: pct },
  scanlines: { key: 'scanlines', label: 'Líneas de barrido', min: 0, max: 1, step: 0.01, format: pct },
  mask: { key: 'mask', label: 'Máscara de fósforo', min: 0, max: 1, step: 0.01, format: pct },
  crtGlow: { key: 'crtGlow', label: 'Brillo del fósforo', min: 0, max: 1, step: 0.01, format: pct },
  lens: { key: 'softness', label: 'Lente antiguo', min: 0, max: 1, step: 0.01, format: pct },
  collodion: { key: 'chemistry', label: 'Colodión disparejo', min: 0, max: 1, step: 0.01, format: pct },
  plateEdge: { key: 'gate', label: 'Orillas de la placa', min: 0, max: 1, step: 0.01, format: pct },
  rust: { key: 'tone', label: 'Años y óxido', min: 0, max: 1, step: 0.01, format: pct },
  dot: { key: 'dot', label: 'Tamaño del punto', min: 0.5, max: 3, step: 0.01, format: (v) => `${v.toFixed(2)}×` },
  inkColor: { key: 'inkColor', label: 'Color', min: 0, max: 1, step: 0.01, format: pct },
  misreg: { key: 'misreg', label: 'Registro corrido', min: 0, max: 1, step: 0.01, format: pct },
  dotGain: { key: 'dotGain', label: 'Tinta corrida', min: 0, max: 1, step: 0.01, format: pct },
  grainDot: { key: 'dot', label: 'Tamaño del grano', min: 0.5, max: 3, step: 0.01, format: (v) => `${v.toFixed(2)}×` },
  uneven: { key: 'dotGain', label: 'Tinta despareja', min: 0, max: 1, step: 0.01, format: pct },
  palette: { key: 'palette', label: 'Tintas', min: 0, max: 4, step: 1, format: (v) => RISO_PALETTES[Math.round(v)] ?? '' },
  paperAge: { key: 'tone', label: 'Papel amarillento', min: 0, max: 1, step: 0.01, format: pct },
  gate: { key: 'gate', label: 'Ventanilla del proyector', min: 0, max: 1, step: 0.01, format: pct },
  generation: { key: 'generation', label: 'Copia de copia', min: 1, max: 4, step: 1, format: (v) => (v <= 1 ? 'original' : `${Math.round(v)}.ª generación`) },
} satisfies Record<string, SliderDef>;

/** Controles de la tele de tubo, para mostrarlos también en el VHS cuando se ve en una. */
export const CRT_SLIDERS: SliderDef[] = [S.curvature, S.scanlines, S.mask, S.crtGlow];

export const BASE: Params = {
  intensity: 1, exposure: 0, temperature: 0, grain: 1, grainSize: 1, halation: 1, bloom: 0.6,
  vignette: 0.4, softness: 0, tone: 0, flash: 0, bleed: 1, tracking: 0.4, noise: 1, sharpen: 1,
  quality: 70, aberration: 0, chemistry: 0.5, showDate: 1, leak: 0, dust: 0, border: 0,
  composite: 0, wear: 0, generation: 1, osd: 1, ratio43: 0,
  crt: 0, curvature: 0.5, scanlines: 0.7, mask: 0.6, crtGlow: 0.5, gate: 0,
  dot: 1, inkColor: 1, misreg: 0.3, dotGain: 0.3, palette: 0,
};

/** Ajustes de película comunes: fugas de luz, polvo y años. */
const FILM_EXTRAS = [S.leak, S.dust, S.age];

// Orden de la galería. El id es el número del efecto en los shaders.
export const EFFECTS: EffectDef[] = [
  {
    id: 0, name: 'Retrato 400', family: 'Película',
    description: 'Negativo color de sensibilidad 400: contraste suave, piel cálida, grano fino y halación en las luces.',
    sliders: [S.intensity, S.exposure, S.temperature, S.grain, S.grainSize, S.halation, S.bloom, S.vignette, ...FILM_EXTRAS],
    defaults: {}, hasDate: false, aux: 'film', canBorder: true,
  },
  {
    id: 6, name: 'Diario 200', family: 'Película',
    description: 'Negativo color de consumo, el de los rollos de supermercado: colores vivos, sombras algo verdes y grano fino.',
    sliders: [S.intensity, S.exposure, S.temperature, S.grain, S.halation, S.vignette, ...FILM_EXTRAS],
    defaults: { grain: 0.9, halation: 0.8, bloom: 0.4, vignette: 0.35 }, hasDate: false, aux: 'film', canBorder: true,
  },
  {
    id: 7, name: 'Cine 500T', family: 'Película',
    description: 'Negativo de cine para luz de tungsteno: sombras azul verdosas, piel cálida y halación roja intensa alrededor de las luces.',
    sliders: [S.intensity, S.exposure, S.temperature, S.grain, S.grainSize, S.halation, S.bloom, S.vignette, ...FILM_EXTRAS],
    defaults: { grain: 1.1, grainSize: 1.15, halation: 1.2, bloom: 0.8, vignette: 0.35 }, hasDate: false, aux: 'film', canBorder: true,
  },
  {
    id: 8, name: 'Diapositiva 100', family: 'Película',
    description: 'Película positiva de sensibilidad 100: alto contraste, negros profundos, color saturado y grano muy fino.',
    sliders: [S.intensity, S.exposure, S.temperature, S.grain, S.halation, S.vignette, ...FILM_EXTRAS],
    defaults: { grain: 0.8, halation: 0.6, bloom: 0.4, vignette: 0.45 }, hasDate: false, aux: 'film', canBorder: true,
  },
  {
    id: 1, name: 'Plata 400', family: 'Película',
    description: 'Blanco y negro clásico de sensibilidad 400: tonos profundos, grano de plata visible y virado opcional.',
    sliders: [S.intensity, S.exposure, S.grain, S.grainSize, S.halation, S.vignette, S.sepia, S.leak, S.dust],
    defaults: { grain: 1, grainSize: 1.1, halation: 0.4, bloom: 0.3, vignette: 0.45 }, hasDate: false, aux: 'film', canBorder: true,
  },
  {
    id: 9, name: 'Revelado cruzado', family: 'Película',
    description: 'Diapositiva revelada como negativo: contraste fuerte, amarillos y verdes intensos, sombras azules.',
    sliders: [S.intensity, S.exposure, S.temperature, S.grain, S.halation, S.vignette, ...FILM_EXTRAS],
    defaults: { grain: 1, halation: 0.8, vignette: 0.6 }, hasDate: false, aux: 'film', canBorder: true,
  },
  {
    id: 13, name: 'Super 8', family: 'Película',
    description: 'Película casera de 8 mm proyectada: color intenso y cálido, negros profundos, grano grueso, lente blando, imagen que baila un poco y orillas oscuras de la ventanilla del proyector.',
    sliders: [S.intensity, S.exposure, S.temperature, S.grain, S.softness, S.vignette, S.halation, S.gate, S.leak, S.dust, S.age],
    defaults: { grain: 0.9, softness: 0.5, vignette: 0.55, halation: 0.6, bloom: 0.5, gate: 0.6, dust: 0.5 },
    hasDate: false, aux: 'film', canBorder: true, super8: true,
  },
  {
    id: 14, name: 'Ferrotipo', family: 'Antigua',
    description: 'Retrato del siglo XIX en placa de hierro con colodión húmedo: solo ve el azul, así los cielos quedan blancos y la piel oscura; tonos café y plata, lente antiguo borroso en las orillas, capa dispareja y óxido.',
    sliders: [S.intensity, S.exposure, S.lens, S.vignette, S.collodion, S.plateEdge, S.rust, S.dust],
    defaults: { softness: 0.6, vignette: 0.7, chemistry: 0.5, gate: 0.5, tone: 0.3, dust: 0.4, border: 1 },
    hasDate: false, aux: 'film', canBorder: true, plate: true,
  },
  {
    id: 15, name: 'Semitono', family: 'Imprenta',
    description: 'Impresión de diario o revista con trama de puntos: cuatro tintas en ángulos distintos, o solo negro como en el diario, con planchas algo corridas, tinta que se esparce y papel que amarillea.',
    sliders: [S.intensity, S.exposure, S.dot, S.inkColor, S.misreg, S.dotGain, S.paperAge],
    defaults: { tone: 0.3 },
    hasDate: false, aux: 'film',
  },
  {
    id: 16, name: 'Risografía', family: 'Imprenta',
    description: 'Impresión de afiche o fanzine en dos o tres tintas planas que se mezclan al superponerse, con grano, tinta despareja, bandas del rodillo y colores algo corridos.',
    sliders: [S.intensity, S.exposure, S.palette, S.grainDot, S.misreg, S.uneven],
    defaults: { misreg: 0.4, dotGain: 0.5 },
    hasDate: false, aux: 'film',
  },
  {
    id: 12, name: 'Foto impresa', family: 'Papel',
    description: 'Copia en papel de los años 70 u 80: colores desteñidos que viran al rojo, blancos amarillentos, textura del papel y margen blanco con orillas gastadas.',
    sliders: [S.intensity, S.exposure, S.temperature, S.age, S.grain, S.vignette, S.dust, S.leak],
    defaults: { tone: 0.55, grain: 0.6, vignette: 0.3, halation: 0.3, bloom: 0.3, dust: 0.3, border: 1 },
    hasDate: false, aux: 'film', printFrame: true,
  },
  {
    id: 2, name: 'Instantánea', family: 'Instantánea',
    description: 'Foto instantánea cuadrada con marco de papel: química suave, negros levantados, luces cremosas y bordes irregulares.',
    sliders: [S.intensity, S.exposure, S.temperature, S.softness, S.chemistry, S.age, S.grain, S.vignette, S.dust],
    defaults: { softness: 0.4, chemistry: 0.5, tone: 0.15, grain: 0.6, vignette: 0.35, halation: 0.5, bloom: 0.8, temperature: 0.1 },
    hasDate: false, aux: 'film', instantFrame: true,
  },
  {
    id: 3, name: 'VHS', family: 'Video',
    description: 'Cinta de video casera: poca resolución, color corrido y desfasado, realce de bordes, ruido de cinta, arcoíris de la señal compuesta y falla de tracking.',
    sliders: [S.intensity, S.exposure, S.bleed, S.composite, S.tapeNoise, S.tracking, S.wear, S.generation, S.edge],
    defaults: { noise: 1, tracking: 0.4, bleed: 1, sharpen: 1, composite: 0.5, wear: 0.25, generation: 1, osd: 1 }, hasDate: true, aux: 'vhs',
  },
  {
    id: 11, name: 'Tele de tubo', family: 'Video',
    description: 'La foto vista en un televisor de tubo: pantalla curva, líneas del barrido, franjas de fósforo de colores y un brillo suave alrededor de las luces.',
    sliders: [S.intensity, S.exposure, S.curvature, S.scanlines, S.mask, S.crtGlow, S.composite, S.bleed],
    defaults: { noise: 0.15, tracking: 0, wear: 0, generation: 1, composite: 0.5, bleed: 0.6, sharpen: 0.6, osd: 0, showDate: 0, crt: 1 },
    hasDate: false, aux: 'vhs',
  },
  {
    id: 4, name: 'Desechable', family: 'Cámaras',
    description: 'Cámara desechable con flash: lente de plástico, esquinas blandas, aberración, película de consumo y fecha naranja.',
    sliders: [S.intensity, S.exposure, S.flash, S.grain, S.halation, S.vignette, S.softness, S.aberration, ...FILM_EXTRAS],
    defaults: { flash: 0.45, grain: 1.1, grainSize: 1.3, halation: 0.9, vignette: 0.6, softness: 0.6, aberration: 1, bloom: 0.5 },
    hasDate: true, aux: 'film', canBorder: true,
  },
  {
    id: 10, name: 'Lomo', family: 'Cámaras',
    description: 'Cámara de juguete rusa: viñeta muy marcada, color saturado, esquinas blandas y fugas de luz por el respaldo.',
    sliders: [S.intensity, S.exposure, S.temperature, S.grain, S.vignette, S.softness, S.aberration, S.halation, ...FILM_EXTRAS],
    defaults: { grain: 1.15, grainSize: 1.2, vignette: 0.75, softness: 0.7, aberration: 0.8, halation: 0.9, bloom: 0.6, leak: 0.45 },
    hasDate: false, aux: 'film', canBorder: true,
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

export function geometry(fx: EffectDef, W: number, H: number, p?: Params): Geometry {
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
  if (fx.aux === 'vhs' && p && p.ratio43 > 0.5) {
    // Cuadro de televisión 4:3, recortado al centro.
    let cw = W, ch = H;
    if (W / H > 4 / 3) cw = Math.round((H * 4) / 3);
    else ch = Math.round((W * 3) / 4);
    return { outW: cw, outH: ch, rect: [0, 0, cw, ch], crop: [Math.floor((W - cw) / 2), Math.floor((H - ch) / 2)] };
  }
  if (fx.printFrame && p && p.border > 0.5) {
    // Margen de papel blanco de las copias antiguas.
    const m = Math.round(0.05 * Math.min(W, H));
    return { outW: W + 2 * m, outH: H + 2 * m, rect: [m, m, W, H], crop: [0, 0] };
  }
  if (fx.plate && p && p.border > 0.5) {
    // Placa de metal: la imagen queda al centro y alrededor se ve la laca negra.
    const m = Math.round(0.06 * Math.min(W, H));
    return { outW: W + 2 * m, outH: H + 2 * m, rect: [m, m, W, H], crop: [0, 0] };
  }
  if (fx.super8 && p && p.border > 0.5) {
    // Super 8: cuadro de 5,79 x 4,01 mm en película de 8 mm. Las perforaciones van en un
    // solo lado (1,6 mm de borde) y entre cuadros hay una línea fina.
    const s = Math.max(W, H) / 5.79;
    const perfSide = Math.round(1.6 * s);
    const other = Math.round(0.586 * s);
    const along = Math.round(0.9 * s);
    if (W >= H) return { outW: W + perfSide + other, outH: H + 2 * along, rect: [perfSide, along, W, H], crop: [0, 0] };
    return { outW: W + 2 * along, outH: H + perfSide + other, rect: [along, perfSide, W, H], crop: [0, 0] };
  }
  if (fx.canBorder && p && p.border > 0.5) {
    // Película de 35 mm: cuadro de 36 x 24 mm en una tira de 35 mm de ancho.
    // Las perforaciones van por los lados largos (5,5 mm de borde); entre cuadros, 1,5 mm.
    const s = Math.max(W, H) / 36;
    const along = Math.round(1.5 * s);
    const across = Math.round(5.5 * s);
    const landscape = W >= H;
    const [bx, by] = landscape ? [along, across] : [across, along];
    return { outW: W + 2 * bx, outH: H + 2 * by, rect: [bx, by, W, H], crop: [0, 0] };
  }
  return { outW: W, outH: H, rect: [0, 0, W, H], crop: [0, 0] };
}
