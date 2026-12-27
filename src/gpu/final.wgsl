// Pase final, por píxel de salida. Lo comparten la vista previa, la lupa y la exportación
// por mosaicos. Todo lo que necesita vecinos lejanos ya viene en los mapas auxiliares
// (halación, difusión, suavidad, cuadro de video, imagen de cámara), calculados una vez
// para la imagen entera; por eso cualquier tamaño de mosaico da el mismo resultado.

@group(0) @binding(1) var samp: sampler;
@group(0) @binding(2) var src: texture_2d<f32>;    // sRGB: textureLoad devuelve luz lineal
@group(0) @binding(3) var aux0: texture_2d<f32>;
@group(0) @binding(4) var aux1: texture_2d<f32>;
@group(0) @binding(5) var aux2: texture_2d<f32>;

const FX_RETRATO: u32 = 0u;
const FX_PLATA: u32 = 1u;
const FX_INSTANT: u32 = 2u;
const FX_VHS: u32 = 3u;
const FX_DESECHABLE: u32 = 4u;
const FX_CCD: u32 = 5u;
const FX_DIARIO: u32 = 6u;
const FX_CINE: u32 = 7u;
const FX_DIAPO: u32 = 8u;
const FX_CRUZADO: u32 = 9u;
const FX_LOMO: u32 = 10u;
const FX_CRT: u32 = 11u;
const FX_PRINT: u32 = 12u;
const FX_SUPER8: u32 = 13u;
const FX_TINTYPE: u32 = 14u;
const FX_HALFTONE: u32 = 15u;
const FX_RISO: u32 = 16u;
const FX_PLACA: u32 = 17u;
const FX_CAJON: u32 = 18u;
const FX_JUGUETE: u32 = 19u;
const FX_PEZ: u32 = 20u;
const FX_NOCHE: u32 = 21u;
const FX_CONSOLA: u32 = 22u;
const FX_ESCENA: u32 = 23u;

// Lee la fuente con interpolación bilineal. p: píxel de fuente (centro = .5) en la escala del render.
fn srcAt(p: vec2f) -> vec3f {
  let pc = clamp(p, vec2f(0.5), u.c.xy - 0.5);
  let q = pc - u.b.xy - 0.5;
  let dims = vec2i(textureDimensions(src));
  let i0 = vec2i(floor(q));
  let f = q - floor(q);
  let a = textureLoad(src, clamp(i0, vec2i(0), dims - 1), 0).rgb;
  let b = textureLoad(src, clamp(i0 + vec2i(1, 0), vec2i(0), dims - 1), 0).rgb;
  let c = textureLoad(src, clamp(i0 + vec2i(0, 1), vec2i(0), dims - 1), 0).rgb;
  let d = textureLoad(src, clamp(i0 + vec2i(1, 1), vec2i(0), dims - 1), 0).rgb;
  return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

struct Emul {
  k: vec3f, shift: vec3f, lift: vec3f, top: vec3f,
  sat: f32, grainCell: f32, grainAmt: f32, mono: f32,
  halTint: vec3f, halGain: f32,
  shadowTint: vec3f, highTint: vec3f, vig: f32,
  dustDark: f32,  // 1 en positivos (diapositiva): el polvo se ve oscuro
}

fn emulsion(fx: u32) -> Emul {
  var e: Emul;
  // Retrato 400: negativo suave, piel cálida, sombras algo frías.
  e.k = vec3f(1.02, 1.0, 0.97); e.shift = vec3f(0.30, 0.22, 0.10);
  e.lift = vec3f(0.0065, 0.0062, 0.0075); e.top = vec3f(0.985, 0.972, 0.945);
  e.sat = 1.02; e.grainCell = 0.00042; e.grainAmt = 0.95; e.mono = 0.0;
  e.halTint = vec3f(1.0, 0.30, 0.07); e.halGain = 1.6;
  e.shadowTint = vec3f(0.98, 1.0, 1.03); e.highTint = vec3f(1.02, 1.0, 0.965); e.vig = 1.0; e.dustDark = 0.0;
  if (fx == FX_PLATA) {
    // Plata 400: blanco y negro pancromático, grano de plata marcado, base con antihalo.
    e.k = vec3f(1.22); e.shift = vec3f(0.10);
    e.lift = vec3f(0.007); e.top = vec3f(0.965);
    e.sat = 0.0; e.grainCell = 0.00055; e.grainAmt = 1.35; e.mono = 1.0;
    e.halTint = vec3f(0.9); e.halGain = 0.6;
    e.shadowTint = vec3f(1.0); e.highTint = vec3f(1.0);
  } else if (fx == FX_INSTANT) {
    // Instantánea: positivo directo, negros levantados y fríos, luces cremosas.
    e.k = vec3f(1.02, 0.98, 0.88); e.shift = vec3f(0.20, 0.16, -0.02);
    e.lift = vec3f(0.020, 0.031, 0.036); e.top = vec3f(0.95, 0.925, 0.84);
    e.sat = 1.02; e.grainCell = 0.0003; e.grainAmt = 0.5;
    e.halTint = vec3f(1.0, 0.55, 0.3); e.halGain = 0.8;
    e.shadowTint = vec3f(0.86, 1.02, 1.06); e.highTint = vec3f(1.05, 1.0, 0.90); e.vig = 0.8;
  } else if (fx == FX_DESECHABLE) {
    // Película de consumo 400 en cámara desechable: saturada y con sombras verdosas.
    e.k = vec3f(1.10, 1.07, 1.0); e.shift = vec3f(0.10, 0.12, -0.04);
    e.lift = vec3f(0.009, 0.015, 0.012); e.top = vec3f(0.98, 0.968, 0.92);
    e.sat = 1.14; e.grainCell = 0.0006; e.grainAmt = 1.3;
    e.halTint = vec3f(1.0, 0.32, 0.08); e.halGain = 1.4;
    e.shadowTint = vec3f(0.93, 1.04, 0.98); e.highTint = vec3f(1.03, 1.0, 0.94); e.vig = 1.2;
  } else if (fx == FX_DIARIO) {
    // Diario 200: negativo de consumo, colores vivos y sombras verdosas, grano fino.
    e.k = vec3f(1.14, 1.09, 0.98); e.shift = vec3f(0.24, 0.12, -0.16);
    e.lift = vec3f(0.007, 0.009, 0.007); e.top = vec3f(0.99, 0.965, 0.89);
    e.sat = 1.16; e.grainCell = 0.00040; e.grainAmt = 0.95;
    e.halTint = vec3f(1.0, 0.36, 0.08); e.halGain = 1.3;
    e.shadowTint = vec3f(0.97, 1.03, 0.94); e.highTint = vec3f(1.04, 1.0, 0.92);
  } else if (fx == FX_CINE) {
    // Cine 500T: negativo de cine para tungsteno, sombras azul verdosas y halación roja fuerte.
    e.k = vec3f(0.98, 0.97, 0.96); e.shift = vec3f(-0.16, 0.08, 0.26);
    e.lift = vec3f(0.005, 0.011, 0.018); e.top = vec3f(0.965, 0.975, 0.985);
    e.sat = 0.98; e.grainCell = 0.0005; e.grainAmt = 1.1;
    e.halTint = vec3f(1.0, 0.12, 0.03); e.halGain = 3.2;
    e.shadowTint = vec3f(0.84, 1.02, 1.12); e.highTint = vec3f(1.05, 1.0, 0.95);
  } else if (fx == FX_DIAPO) {
    // Diapositiva 100: positivo de alto contraste, negros profundos y color saturado.
    e.k = vec3f(1.36, 1.34, 1.32); e.shift = vec3f(0.02, 0.0, 0.05);
    e.lift = vec3f(0.0025, 0.0025, 0.003); e.top = vec3f(0.985, 0.985, 0.98);
    e.sat = 1.12; e.grainCell = 0.0003; e.grainAmt = 0.6;
    e.halTint = vec3f(1.0, 0.4, 0.12); e.halGain = 0.8; e.dustDark = 1.0;
    e.shadowTint = vec3f(0.97, 0.98, 1.06); e.highTint = vec3f(1.0);
  } else if (fx == FX_CRUZADO) {
    // Revelado cruzado: diapositiva en químicos de negativo. Amarillos y verdes fuertes, sombras azules.
    e.k = vec3f(1.32, 1.20, 0.86); e.shift = vec3f(0.08, 0.20, -0.35);
    e.lift = vec3f(0.008, 0.014, 0.040); e.top = vec3f(0.985, 0.99, 0.78);
    e.sat = 1.08; e.grainCell = 0.00045; e.grainAmt = 1.0;
    e.halTint = vec3f(1.0, 0.5, 0.1); e.halGain = 1.2;
    e.shadowTint = vec3f(0.92, 1.05, 1.05); e.highTint = vec3f(1.0);
  } else if (fx == FX_SUPER8) {
    // Super 8: película reversible de cine casero. Color intenso y cálido, negros profundos;
    // el cuadro es tan chico que el grano se ve grueso.
    e.k = vec3f(1.26, 1.20, 1.10); e.shift = vec3f(0.14, 0.02, -0.10);
    e.lift = vec3f(0.006, 0.004, 0.005); e.top = vec3f(0.985, 0.955, 0.88);
    e.sat = 1.10; e.grainCell = 0.0011; e.grainAmt = 1.6;
    e.halTint = vec3f(1.0, 0.35, 0.1); e.halGain = 1.3;
    e.shadowTint = vec3f(1.03, 0.97, 0.98); e.highTint = vec3f(1.05, 1.0, 0.88); e.vig = 1.3; e.dustDark = 1.0;
  } else if (fx == FX_PRINT) {
    // Foto impresa: copia en papel brillante de laboratorio, algo plana y de blancos cálidos.
    e.k = vec3f(1.02, 1.0, 0.96); e.shift = vec3f(0.14, 0.08, -0.02);
    e.lift = vec3f(0.016, 0.014, 0.012); e.top = vec3f(0.945, 0.93, 0.87);
    e.sat = 0.98; e.grainCell = 0.00032; e.grainAmt = 0.7;
    e.halTint = vec3f(1.0, 0.6, 0.35); e.halGain = 0.5;
    e.shadowTint = vec3f(1.0); e.highTint = vec3f(1.02, 1.0, 0.95); e.vig = 0.6;
  } else if (fx == FX_LOMO) {
    // Lomo: cámara de juguete con lente simple, color saturado y viñeta muy marcada.
    e.k = vec3f(1.24, 1.20, 1.10); e.shift = vec3f(0.06, 0.05, -0.06);
    e.lift = vec3f(0.006, 0.008, 0.013); e.top = vec3f(0.985, 0.97, 0.91);
    e.sat = 1.18; e.grainCell = 0.00055; e.grainAmt = 1.2;
    e.halTint = vec3f(1.0, 0.3, 0.07); e.halGain = 1.2;
    e.shadowTint = vec3f(0.88, 1.0, 1.12); e.highTint = vec3f(1.05, 1.02, 0.88); e.vig = 1.8;
  } else if (fx == FX_CAJON) {
    // Cámara de cajón: blanco y negro de contraste medio; el tono cálido se da después.
    e.k = vec3f(1.08); e.shift = vec3f(0.14);
    e.lift = vec3f(0.013); e.top = vec3f(0.90);
    e.sat = 0.0; e.grainCell = 0.00050; e.grainAmt = 0.85; e.mono = 1.0;
    e.halTint = vec3f(1.0); e.halGain = 0.9;
    e.shadowTint = vec3f(1.0); e.highTint = vec3f(1.0); e.vig = 1.2;
  } else if (fx == FX_JUGUETE) {
    // Juguete 6x6: color pálido, sombras azules y luces crema.
    e.k = vec3f(1.00, 0.94, 0.80); e.shift = vec3f(0.10, 0.22, 0.12);
    e.lift = vec3f(0.012, 0.020, 0.042); e.top = vec3f(0.97, 0.955, 0.86);
    e.sat = 0.96; e.grainCell = 0.00055; e.grainAmt = 1.0;
    e.halTint = vec3f(1.0, 0.5, 0.25); e.halGain = 1.6;
    e.shadowTint = vec3f(0.84, 1.0, 1.18); e.highTint = vec3f(1.04, 1.01, 0.90); e.vig = 1.0;
  } else if (fx == FX_PEZ) {
    // Ojo de pez: película de consumo con color fuerte.
    e.k = vec3f(1.18, 1.14, 1.06); e.shift = vec3f(0.10, 0.10, 0.0);
    e.lift = vec3f(0.006, 0.009, 0.010); e.top = vec3f(0.985, 0.97, 0.92);
    e.sat = 1.14; e.grainCell = 0.0006; e.grainAmt = 1.15;
    e.halTint = vec3f(1.0, 0.35, 0.1); e.halGain = 1.2;
    e.shadowTint = vec3f(0.92, 1.02, 1.05); e.highTint = vec3f(1.03, 1.0, 0.94); e.vig = 1.0;
  } else if (fx == FX_ESCENA) {
    // Escena de cine: copia de proyección, contraste medio y grano fino.
    e.k = vec3f(1.16, 1.12, 1.06); e.shift = vec3f(-0.02, -0.04, -0.06);
    e.lift = vec3f(0.0045, 0.0065, 0.0085); e.top = vec3f(0.965, 0.955, 0.925);
    e.sat = 1.04; e.grainCell = 0.00036; e.grainAmt = 0.8;
    e.halTint = vec3f(1.0, 0.42, 0.16); e.halGain = 1.4;
    e.shadowTint = vec3f(1.0); e.highTint = vec3f(1.0); e.vig = 1.0;
  }
  return e;
}

fn filmCurve(x: vec3f, e: Emul) -> vec3f {
  let stops = log2(max(x, vec3f(1e-6)) / 0.18);
  let x0 = 1.5163 / e.k;
  let l = 1.0 / (1.0 + exp(-e.k * (stops + e.shift - x0)));
  return e.lift + (e.top - e.lift) * l;
}

// Saturación por densidad de colorantes: los colores fuertes se oscurecen en vez de encenderse,
// que es lo que distingue a la película de una saturación digital.
fn dyeSat(f: vec3f, s: f32) -> vec3f {
  let D = -log2(max(f, vec3f(1e-4)));
  let m = dot(D, vec3f(0.30, 0.50, 0.20));
  let w = mix(s, min(s, 1.0), smoothstep(4.0, 8.0, m));
  return exp2(-max(vec3f(m) + (D - m) * w, vec3f(0.0)));
}

// Años: el colorante cian se pierde primero (la copia vira a rojo) y la base amarillea.
fn agedDyes(f: vec3f, age: f32) -> vec3f {
  var D = -log2(max(f, vec3f(1e-4)));
  D *= mix(vec3f(1.0), vec3f(0.62, 0.86, 0.84), age);
  var g = exp2(-D);
  g = mix(g, vec3f(luma(g)), age * 0.12);
  return g * mix(vec3f(1.0), vec3f(0.98, 0.925, 0.80), age) + vec3f(0.020, 0.012, 0.006) * age;
}

fn grainOctave(pf: vec2f, cell: f32, seed: u32) -> f32 {
  let px = u.c.z;
  let c = max(cell, px);
  let a = min(1.0, cell / px);
  return a * valueNoise(pf / c - 0.5, seed);
}

// Grano en tres tamaños: fino, medio y grumos; la red se gira para que no se note su cuadrícula.
fn grainField(pf: vec2f, cell: f32, seed: u32) -> f32 {
  let pr = vec2f(0.8 * pf.x - 0.6 * pf.y, 0.6 * pf.x + 0.8 * pf.y);
  return 1.05 * grainOctave(pf, cell, seed) + 0.45 * grainOctave(pr, cell * 0.5, seed ^ 0x51ed27u)
    + 0.60 * grainOctave(pr, cell * 2.3, seed ^ 0x2f6e2bu);
}

// La película resuelve menos que un sensor moderno: a tamaño completo la foto se suaviza apenas.
fn srcFilm(p: vec2f) -> vec3f {
  var c = srcAt(p);
  let rad = 0.00042 / u.c.z;
  if (rad > 0.7) {
    let a = srcAt(p + vec2f(rad, rad * 0.4)) + srcAt(p + vec2f(-rad * 0.4, rad))
      + srcAt(p - vec2f(rad, rad * 0.4)) + srcAt(p - vec2f(-rad * 0.4, rad));
    c = mix(c, a * 0.25, 0.6);
  }
  return c;
}


// Fugas de luz: luz que entra por el respaldo o el borde del rollo. Rojo en el borde,
// naranja hacia adentro. La forma sale de la semilla (botón Variar).
fn lightLeak(uvImg: vec2f, seed: u32) -> vec3f {
  var total = vec3f(0.0);
  for (var i = 0u; i < 2u; i++) {
    let hs = seed * 7u + i * 131u + 17u;
    if (i == 1u && hash01(vec2i(9, 9), hs) < 0.5) { continue; }
    let side = u32(hash01(vec2i(1, 1), hs) * 4.0) % 4u;
    let t0 = 0.15 + 0.7 * hash01(vec2i(2, 2), hs);
    var d = uvImg.x;
    var along = uvImg.y;
    if (side == 1u) { d = 1.0 - uvImg.x; }
    if (side == 2u) { d = uvImg.y; along = uvImg.x; }
    if (side == 3u) { d = 1.0 - uvImg.y; along = uvImg.x; }
    let reach = 0.06 + 0.12 * hash01(vec2i(3, 3), hs);
    let width = 0.12 + 0.2 * hash01(vec2i(4, 4), hs);
    let n = valueNoise(vec2f(along * 4.0, d * 3.0) + f32(i) * 7.3, hs + 5u) * 0.5 + 0.5;
    let shape = exp(-d / (reach * (0.6 + 0.8 * n))) * exp(-pow((along - t0) / width, 2.0));
    let col = mix(vec3f(1.0, 0.18, 0.04), vec3f(1.0, 0.62, 0.22), exp(-d * 10.0) * 0.8 + 0.2 * n);
    total += col * shape * select(0.6, 1.0, i == 0u);
  }
  return total;
}

// Polvo, pelos y rayas del escaneo. Todo se define en unidades de cuadro, así se ve
// igual en la vista previa y en la exportación, y no depende de los mosaicos.
fn dustCover(pf: vec2f, seed: u32, amount: f32) -> f32 {
  let px = u.c.z;
  var cov = 0.0;
  // Motas.
  let C = 0.03;
  let cell = vec2i(floor(pf / C));
  for (var dy = -1; dy <= 1; dy++) {
    for (var dx = -1; dx <= 1; dx++) {
      let q = cell + vec2i(dx, dy);
      if (hash01(q, seed + 61u) < 0.35 * amount) {
        let ctr = (vec2f(q) + vec2f(hash01(q, seed + 62u), hash01(q, seed + 63u))) * C;
        let rr = C * (0.015 + 0.07 * pow(hash01(q, seed + 64u), 3.0));
        let ang = hash01(q, seed + 65u) * 6.2831853;
        let el = 1.0 + 1.5 * hash01(q, seed + 66u);
        let dv = pf - ctr;
        let rot = vec2f(dv.x * cos(ang) + dv.y * sin(ang), -dv.x * sin(ang) + dv.y * cos(ang));
        let dist = length(vec2f(rot.x, rot.y * el));
        let edge = rr * (0.8 + 0.4 * valueNoise(dv / (rr * 0.6), seed + 67u));
        let w = max(px, rr * 0.15);
        cov = max(cov, (1.0 - smoothstep(edge - w, edge + w, dist)) * min(1.0, rr * 2.0 / px));
      }
    }
  }
  // Pelos: hebras finas y onduladas.
  let C2 = 0.2;
  let cell2 = vec2i(floor(pf / C2));
  for (var dy = -1; dy <= 1; dy++) {
    for (var dx = -1; dx <= 1; dx++) {
      let q = cell2 + vec2i(dx, dy);
      if (hash01(q, seed + 71u) < 0.25 * amount) {
        let ctr = (vec2f(q) + vec2f(hash01(q, seed + 72u), hash01(q, seed + 73u))) * C2;
        let R0 = C2 * (0.15 + 0.35 * hash01(q, seed + 74u));
        let a0 = hash01(q, seed + 75u) * 6.2831853;
        let span = 0.6 + 1.2 * hash01(q, seed + 76u);
        let dv = pf - ctr;
        let da = fract((atan2(dv.y, dv.x) - a0) / 6.2831853) * 6.2831853;
        if (da < span) {
          let R = R0 * (1.0 + 0.16 * valueNoise(vec2f(da * 2.4, 0.5), hashU(q, seed + 78u)) + 0.012 * valueNoise(vec2f(da * 9.0, 2.5), hashU(q, seed + 79u)));
          let thick = (0.00022 + 0.0003 * hash01(q, seed + 77u)) * (0.75 + 0.25 * sin(da * 7.0));
          let dist = abs(length(dv) - R);
          let w = max(px * 0.7, thick * 0.5);
          let ends = smoothstep(0.0, 0.15, da) * smoothstep(span, span - 0.15, da);
          cov = max(cov, (1.0 - smoothstep(thick, thick + w, dist)) * min(1.0, thick * 2.0 / px) * ends);
        }
      }
    }
  }
  // Rayas verticales a lo largo de la tira.
  for (var i = 0; i < 3; i++) {
    let hs = seed + 81u + u32(i) * 13u;
    if (hash01(vec2i(i, 0), hs) < 0.45 * amount) {
      let x = hash01(vec2i(i, 1), hs) * u.imgRect.z * px + 0.002 * sin(pf.y * 9.0 + f32(i));
      let thick = 0.00025 + 0.0003 * hash01(vec2i(i, 2), hs);
      let dist = abs(pf.x - x);
      let fade = smoothstep(0.2, 0.6, valueNoise(vec2f(pf.y * 6.0, f32(i)), hs) * 0.5 + 0.5);
      cov = max(cov, (1.0 - smoothstep(thick, thick + max(px * 0.7, thick * 0.5), dist)) * min(1.0, thick * 2.0 / px) * fade);
    }
  }
  return clamp(cov, 0.0, 1.0);
}

// Película (color o blanco y negro), instantánea, desechable y lomo.
// Ventanilla del proyector de Super 8: orillas oscuras e irregulares, esquinas redondas
// y un pelo atrapado en la ventanilla que se proyecta como una línea oscura.
fn super8Gate(imgLocal: vec2f, seed: u32) -> f32 {
  let g = u.o.x;
  let rect = u.imgRect;
  let mn = min(rect.z, rect.w);
  let pl = imgLocal / mn;
  let half = rect.zw / mn * 0.5;
  let px = 1.0 / mn;
  let rad = 0.05 + 0.06 * g;
  let inset = 0.004 + 0.02 * g;
  let wob = (valueNoise(pl * 7.0, seed + 83u) * 0.0025 + valueNoise(pl * 60.0, seed + 85u) * 0.0007) * g;
  let q = abs(pl - half) - (half - inset - rad);
  let sd = length(max(q, vec2f(0.0))) + min(max(q.x, q.y), 0.0) - rad + wob;
  let soft = 0.004 + 0.012 * g + px;
  var m = 1.0 - smoothstep(-soft, soft * 0.3, sd);

  // El pelo: entra desde una orilla y se curva hacia adentro.
  var hx = pl.x;
  if ((seed & 1u) == 1u) { hx = 2.0 * half.x - pl.x; }
  let y0 = half.y * (0.4 + 0.8 * hash01(vec2i(5, 9), seed));
  let len = half.y * 0.7;
  let ty = (pl.y - y0) / len;
  let ph = hash01(vec2i(9, 5), seed) * 6.2831853;
  let fx0 = inset + 0.01 + 0.012 * sin(5.0 * ty + ph) + 0.05 * ty * ty;
  let dfx = (0.06 * cos(5.0 * ty + ph) + 0.1 * ty) / len;
  let d = abs(hx - fx0) / sqrt(1.0 + dfx * dfx);
  let along = smoothstep(-0.05, 0.05, ty) * (1.0 - smoothstep(0.9, 1.0, ty));
  let w = 0.0007 + px * 0.5;
  let hair = (1.0 - smoothstep(w - px, w + px, d)) * along * smoothstep(0.15, 0.45, g);
  m *= 1.0 - 0.85 * hair;
  return m;
}

// Ojo de pez: dónde cae cada punto de la imagen redonda en la foto plana. Devuelve la
// posición, cuánto se comprime ahí y la distancia al centro. (Misma fórmula en backend.ts.)
fn fishMap(imgLocal: vec2f) -> vec4f {
  let rect = u.imgRect;
  let q = (imgLocal - rect.zw * 0.5) / (0.47 * rect.z);
  let rho = min(length(q), 1.04);
  let tm = 0.35 + 0.80 * u.n.y;
  let k = tan(min(rho * tm, 1.3)) / tan(tm) * 0.5 * rect.z;
  let cs = cos(min(rho * tm, 1.3));
  let sc = tm / (cs * cs * tan(tm)) * 0.5 / 0.47;
  return vec4f(rect.zw * 0.5 + normalize(q + vec2f(1e-6)) * k, sc, rho);
}

// Tubo negro del lente alrededor de la imagen redonda, con un reflejo en el borde.
fn fishBarrel(v: vec3f, imgLocal: vec2f, seed: u32) -> vec3f {
  let rect = u.imgRect;
  let q = (imgLocal - rect.zw * 0.5) / (0.47 * rect.z);
  let d = length(q);
  let px = 1.0 / (0.47 * rect.z);
  let a = atan2(q.y, q.x);
  let edge = 1.0 - smoothstep(0.985 - px, 0.998 + px, d);
  var tube = vec3f(0.022, 0.021, 0.024);
  let ring = exp(-pow((d - 1.012) / 0.006, 2.0)) * (0.35 + 0.65 * pow(0.5 + 0.5 * cos(a + 2.1), 3.0));
  tube += vec3f(0.20, 0.17, 0.22) * ring + vec3f(0.05) * exp(-pow((d - 1.05) / 0.01, 2.0)) * pow(0.5 + 0.5 * cos(a - 0.9), 4.0);
  tube += valueNoise(q * 300.0, seed + 175u) * 0.004;
  return mix(tube, v, edge);
}

fn filmPath(fx: u32, srcP: vec2f, uvImg: vec2f, uvSrc: vec2f, pf: vec2f, imgLocal: vec2f) -> vec3f {
  let e = emulsion(fx);
  let seed = u32(u.c.w);
  let exposure = u.d.w;
  let rect = u.imgRect;

  let aspect = rect.zw / max(rect.z, rect.w);
  let dv = (uvImg - 0.5) * aspect;
  let r = length(dv) / length(aspect * 0.5);

  var orig = srcFilm(srcP);
  if (fx == FX_PEZ) {
    // En las orillas la imagen se comprime: se promedian varias muestras.
    let sc = fishMap(imgLocal).z;
    if (sc > 1.2) {
      let h = 0.3 * sc;
      orig = 0.25 * (srcAt(srcP + vec2f(h, h)) + srcAt(srcP + vec2f(-h, h)) + srcAt(srcP + vec2f(h, -h)) + srcAt(srcP - vec2f(h, h)));
    }
  }
  // Aberración cromática lateral de un lente simple: rojo y azul se separan hacia los bordes.
  if (u.h.z > 0.0) {
    let dir = normalize(dv + vec2f(1e-6));
    let off = 0.0014 * u.h.z * r * r / u.c.z;
    orig = vec3f(srcAt(srcP + dir * off).r, orig.g, srcAt(srcP - dir * off).b);
  }

  // Rango recuperado en luces cortadas, exposición y balance.
  let hl = smoothstep(0.55, 1.0, luma(orig));
  var c = orig * (1.0 + 3.0 * hl * hl) * exposure;
  let t = u.e.x;
  let wb = vec3f(1.0 + 0.12 * t, 1.0, 1.0 - 0.12 * t);
  c *= wb / luma(wb);
  if (fx == FX_SUPER8) {
    // Luz despareja de la lámpara del proyector.
    c *= 1.0 + 0.07 * valueNoise(uvImg * 1.3, seed + 81u);
  }

  // Lente blando: hacia las esquinas en la desechable, parejo en la instantánea.
  if (u.f.z > 0.0) {
    let soft = textureSampleLevel(aux2, samp, uvSrc, 0.0).rgb * wb / luma(wb);
    var w = u.f.z * 0.55;
    if (fx == FX_DESECHABLE || fx == FX_LOMO) { w = u.f.z * 0.9 * smoothstep(0.25, 1.0, r); }
    if (fx == FX_SUPER8) { w = u.f.z * (0.95 + 0.4 * smoothstep(0.3, 1.0, r)); }
    if (fx == FX_JUGUETE) { w = u.f.z * (0.35 + 0.65 * smoothstep(0.15, 0.75, r)); }
    if (fx == FX_CAJON) { w = u.f.z * (0.25 + 0.75 * smoothstep(0.2, 0.9, r)); }
    if (fx == FX_PEZ) { w = u.f.z * smoothstep(0.45, 0.72, r); }
    c = mix(c, soft, clamp(w, 0.0, 1.0));
  }

  // Flash frontal: centro iluminado, fondo que se apaga.
  if ((fx == FX_DESECHABLE || fx == FX_PEZ) && u.g.x > 0.0) {
    c *= mix(1.0, 1.3 * exp(-r * r * 1.7) + 0.18, u.g.x);
  }

  // Doble exposición: el rollo no avanzó y se suma otra toma corrida.
  if (fx == FX_JUGUETE && u.m.x > 0.0) {
    var g = textureSampleLevel(aux2, samp, vec2f(1.0 - uvSrc.x, uvSrc.y) + vec2f(0.05, -0.07), 0.0).rgb;
    c = c * (1.0 - 0.35 * u.m.x) + g * u.m.x * 0.65;
  }

  // Viñeta tipo cos^4.
  let tv = u.f.y * 1.1 * r * e.vig;
  c *= 1.0 / ((1.0 + tv * tv) * (1.0 + tv * tv));

  // El lente de juguete no cubre el cuadrado: las esquinas se pierden en negro.
  if (fx == FX_JUGUETE) {
    let dc = length(uvImg - 0.5) * 2.0 + 0.02 * valueNoise(uvImg * 4.0, seed + 171u);
    c *= 1.0 - 0.94 * min(u.f.y * 1.4, 1.0) * smoothstep(0.80, 1.30, dc);
  }

  // Cine: verdes y azules se juntan hacia el verde azulado, y destello a lo ancho.
  if (fx == FX_ESCENA) {
    let g = u.h.w;
    let cy = 0.5 * (c.g + c.b);
    c = vec3f(c.r, mix(c.g, cy, 0.30 * g * step(c.r, c.g)), mix(c.b, cy, 0.22 * g));
    c += vec3f(0.16, 0.42, 1.0) * textureSampleLevel(aux2, samp, uvSrc, 0.0).r * u.g.x * 7.0;
  }

  // Fugas de luz: exponen la película igual que la escena.
  if (u.k.x > 0.0) {
    c += lightLeak(uvImg, seed) * u.k.x * 0.9;
  }

  // Halación y difusión.
  let hal = textureSampleLevel(aux0, samp, uvSrc, 0.0).r;
  c += e.halTint * hal * u.e.w * e.halGain;
  c += textureSampleLevel(aux1, samp, uvSrc, 0.0).rgb * u.f.x * 0.25;

  if (e.mono > 0.5) {
    c = vec3f(dot(c, vec3f(0.30, 0.59, 0.11)));
  }

  var film = filmCurve(c, e);
  let lf = luma(film);
  if (e.mono < 0.5) { film = dyeSat(film, e.sat); }
  film *= mix(e.shadowTint, e.highTint, smoothstep(0.02, 0.5, lf));

  if (fx == FX_ESCENA) {
    let split = mix(vec3f(0.74, 1.02, 1.20), vec3f(1.10, 1.0, 0.83), smoothstep(0.03, 0.62, lf));
    film *= mix(vec3f(1.0), split, u.h.w);
  }
  if (fx == FX_CAJON) {
    film = vec3f(lf) * mix(vec3f(1.0, 0.985, 0.95), vec3f(1.03, 0.92, 0.74), u.f.w) + vec3f(0.030, 0.022, 0.014) * u.f.w;
  }
  if (fx == FX_PLATA && u.f.w > 0.0) {
    // Virado sepia: sombras café, luces crema.
    let tint = mix(vec3f(0.62, 0.42, 0.25), vec3f(1.0, 0.94, 0.82), smoothstep(0.0, 0.7, lf));
    film = mix(film, vec3f(lf) * tint * 1.08, u.f.w);
  }
  if (fx != FX_PLATA && fx != FX_INSTANT && fx != FX_CAJON && u.f.w > 0.0) {
    film = agedDyes(film, u.f.w);
  }
  if (fx == FX_INSTANT) {
    // Revelado disparejo: la pasta química se reparte peor cerca de los bordes.
    let edge = min(min(uvImg.x, 1.0 - uvImg.x), min(uvImg.y, 1.0 - uvImg.y));
    let n = valueNoise(uvImg * 5.0, seed + 29u) * 0.5 + 0.5;
    let band = 1.0 - smoothstep(0.0, 0.05 + 0.06 * n, edge);
    film = mix(film, film * vec3f(1.05, 1.02, 0.86) + vec3f(0.05, 0.04, 0.0), band * u.h.w * 0.8);
    let blot = smoothstep(0.6, 0.95, valueNoise(uvImg * 2.5, seed + 31u) * 0.5 + 0.5) * u.h.w;
    film += vec3f(0.035, 0.028, 0.0) * blot;
    // Años: los colorantes se desvanecen y amarillean.
    film = mix(film, film * vec3f(1.0, 0.93, 0.76) * 0.9 + vec3f(0.05, 0.04, 0.02), u.f.w);
  }
  if (fx == FX_DESECHABLE && u.date.w > 0.5) {
    // Fecha impresa con luz en la película: naranja, con su propio halo.
    let ch = min(rect.z, rect.w) * 0.045;
    let origin = vec2f(rect.z * 0.93 - DATE_WIDTH * ch, rect.w * 0.92 - ch);
    let d = dateDist((imgLocal - origin) / ch, u32(u.date.x) % 100u, u32(u.date.y), u32(u.date.z), 0.12, false);
    let px = 1.0 / ch;
    let core = 1.0 - smoothstep(0.07 - px, 0.07 + px, d);
    let glow = exp(-d * d / 0.02);
    film = mix(film, vec3f(1.0, 0.27, 0.045), core * 0.85);
    film += vec3f(1.0, 0.25, 0.03) * glow * 0.3;
  }

  // Grano en espacio perceptual, más visible en medios tonos.
  var v = linearToSrgb(film);
  let vl = luma(v);
  let bell = 0.3 + 2.8 * vl * (1.0 - vl);
  let cell = e.grainCell * u.e.z;
  var n = vec3f(grainField(pf, cell, seed));
  if (e.mono < 0.5) {
    n = n * 0.8 + vec3f(grainOctave(pf, cell * 1.3, seed + 11u), grainOctave(pf, cell * 1.2, seed + 23u), grainOctave(pf, cell * 1.8, seed + 37u)) * 0.6;
  }
  v += n * (0.028 * u.e.y * e.grainAmt * bell);

  // Polvo del escaneo: claro en negativos, oscuro en positivos.
  if (u.k.y > 0.0) {
    let dcov = dustCover(pf, seed, u.k.y);
    v = mix(v, select(vec3f(0.93), vec3f(0.06), e.dustDark > 0.5), dcov * 0.9);
  }
  if (fx == FX_SUPER8 && u.o.x > 0.0) {
    v *= super8Gate(imgLocal, seed);
  }
  if (fx == FX_PEZ) { v = fishBarrel(v, imgLocal, seed); }
  if (fx == FX_PRINT) {
    // Textura del papel: fibras finas y un brillo apenas disparejo de la capa satinada.
    let fib = valueNoise(pf * vec2f(900.0, 260.0), seed + 61u) * 0.6 + valueNoise(pf * 2400.0, seed + 63u) * 0.4;
    let sheen = valueNoise(uvImg * 3.0, seed + 67u);
    v *= 1.0 + fib * 0.022 + sheen * 0.015;
    v += (vec3f(0.035, 0.03, 0.02) * u.f.w) * (1.0 - vl);
  }
  return clamp(v, vec3f(0.0), vec3f(1.0));
}

// Haz de electrones: perfil gaussiano por línea, más ancho donde la imagen es clara.
fn beam(dist: f32, c: vec3f) -> vec3f {
  let sigma = mix(vec3f(0.22), vec3f(0.36), clamp(c, vec3f(0.0), vec3f(1.0)));
  return c * exp(-0.5 * dist * dist / (sigma * sigma)) / (sigma * 2.5066);
}

// Tele de tubo: pantalla curva, líneas del barrido, rejilla de fósforo y su brillo.
fn crtDisplay(uvImg: vec2f, gpx: vec2f) -> vec3f {
  let rect = u.imgRect;
  let lines = f32(textureDimensions(aux0).y);
  let curv = u.n.y;

  // Curvatura de la pantalla: el centro se agranda y las orillas se doblan hacia adentro.
  let d0 = uvImg * 2.0 - 1.0;
  let d = d0 * (1.0 + curv * vec2f(0.08, 0.11) * (d0.yx * d0.yx));
  let uv = d * 0.5 + 0.5;

  // Contorno del vidrio con esquinas redondeadas; afuera, el marco negro de la tele.
  let pxUv = 1.5 / rect.zw;
  let rad = 0.02 + 0.05 * curv;
  let q = abs(d) - (vec2f(1.0) - rad);
  let sd = length(max(q, vec2f(0.0))) + min(max(q.x, q.y), 0.0) - rad;
  let inside = 1.0 - smoothstep(-pxUv.y * 2.0, pxUv.y * 2.0, sd);

  // Líneas: se muestrean los centros de las dos líneas vecinas y se suman sus haces.
  let ly = uv.y * lines - 0.5;
  let l0 = floor(ly);
  let f = ly - l0;
  let c0 = srgbToLinear(textureSampleLevel(aux0, samp, vec2f(uv.x, (l0 + 0.5) / lines), 0.0).rgb);
  let c1 = srgbToLinear(textureSampleLevel(aux0, samp, vec2f(uv.x, (l0 + 1.5) / lines), 0.0).rgb);
  let plain = srgbToLinear(textureSampleLevel(aux0, samp, uv, 0.0).rgb);
  let scanned = beam(f, c0) + beam(1.0 - f, c1);
  let pxPerLine = rect.w / lines;
  var c = mix(plain, scanned, clamp((pxPerLine - 1.5) / 2.0, 0.0, 1.0) * u.n.z);

  // Brillo del fósforo: luz que se difunde en el vidrio alrededor de las zonas claras.
  if (u.k.w > 0.0) {
    var glow = vec3f(0.0);
    for (var i = 0; i < 8; i++) {
      let a = f32(i) * 0.7853982;
      let o = vec2f(cos(a), sin(a));
      glow += srgbToLinear(textureSampleLevel(aux0, samp, uv + o * vec2f(2.5 / lines * rect.w / rect.z, 2.5 / lines), 0.0).rgb);
      glow += srgbToLinear(textureSampleLevel(aux0, samp, uv + o * vec2f(7.0 / lines * rect.w / rect.z, 7.0 / lines), 0.0).rgb);
    }
    c += glow / 16.0 * 0.35 * u.k.w;
  }

  // Rejilla de fósforo: franjas rojas, verdes y azules; se apaga si son menores que un píxel.
  let triad = rect.z / 640.0;
  let t = (gpx.x - rect.x) / triad;
  let w = vec3f(0.35) + 1.3 * (0.5 + 0.5 * cos(6.2831853 * (vec3f(t) - vec3f(0.0, 1.0 / 3.0, 2.0 / 3.0))));
  let mfade = clamp((triad - 2.5) / 1.5, 0.0, 1.0) * u.n.w;
  c *= mix(vec3f(1.0), w, mfade);

  // En movimiento, una franja más clara sube despacio (interferencia de la corriente).
  if (u.t.z > 0.5) {
    c *= 1.0 + 0.035 * exp(-pow((fract(uv.y + u.t.x * 0.25) - 0.5) / 0.12, 2.0));
  }
  // Gamma algo más dura del tubo y viñeta leve.
  c = pow(max(c, vec3f(0.0)), vec3f(1.08));
  let r2 = dot(d0, d0) * 0.5;
  c *= 1.0 - 0.18 * r2;

  // Vidrio apagado fuera de la imagen: un gris casi negro con un reflejo suave arriba.
  let glass = vec3f(0.012) + vec3f(0.02) * (1.0 - smoothstep(0.0, 0.6, length(d0 - vec2f(-0.4, -0.7))));
  return linearToSrgb(mix(glass, c, inside));
}

// Óxido: manchas que nacen en las orillas, con borde oscuro y picaduras chicas.
// Devuelve cuánto óxido hay, el borde oscuro que lo rodea y su textura.
fn rustSpots(p: vec2f, nearEdge: f32, age: f32, seed: u32) -> vec3f {
  let n = valueNoise(p * 9.0, seed + 111u) * 0.55 + valueNoise(p * 27.0, seed + 113u) * 0.35
    + valueNoise(p * 80.0, seed + 125u) * 0.24 + valueNoise(p * 240.0, seed + 127u) * 0.16;
  let t = n + nearEdge * 0.95 - (2.05 - 1.15 * age);
  let on = min(age * 3.0, 1.0);
  let pit = smoothstep(1.7, 2.05, valueNoise(p * 130.0, seed + 129u) + nearEdge * 0.45 + (n - 1.0) * 0.55 + age * 0.35) * 0.8;
  let tex = clamp(valueNoise(p * 170.0, seed + 131u) * 0.35 + 0.5, 0.0, 1.0);
  return vec3f(max(smoothstep(0.0, 0.42, t) * 0.92, pit) * on, smoothstep(-0.32, 0.05, t) * on, tex);
}

// Ferrotipo: colodión húmedo sobre hierro con laca negra. La placa solo ve el azul; lo
// expuesto se ve gris plata y lo que no, la laca café oscuro de abajo.
fn tintypePath(srcP: vec2f, uvImg: vec2f, uvSrc: vec2f, pf: vec2f, imgLocal: vec2f) -> vec3f {
  let seed = u32(u.c.w);
  let rect = u.imgRect;
  let aspect = rect.zw / max(rect.z, rect.w);
  let dv = (uvImg - 0.5) * aspect;
  let r = length(dv) / length(aspect * 0.5);

  var c = srcFilm(srcP) * u.d.w;
  // Lente antiguo de retrato: nítido al centro, borroso y en remolino hacia las orillas.
  if (u.f.z > 0.0) {
    let tp = normalize(vec2f(-dv.y, dv.x) + vec2f(1e-6));
    let lpx = 0.006 * max(rect.z, rect.w) * u.f.z * r * r;
    var acc = vec3f(0.0);
    for (var k = -2; k <= 2; k++) {
      acc += textureSampleLevel(aux2, samp, uvSrc + tp * lpx * f32(k) * 0.5 / u.c.xy, 0.0).rgb;
    }
    let w = clamp(u.f.z * (0.25 + 0.75 * smoothstep(0.2, 1.0, r)), 0.0, 1.0);
    c = mix(c, acc / 5.0, w);
  }
  // Sensibilidad al azul y viñeta fuerte.
  var lum = dot(c, vec3f(0.10, 0.34, 0.56)) * 1.5;
  let tv = u.f.y * 1.2 * r;
  lum /= (1.0 + tv * tv) * (1.0 + tv * tv);

  // Colodión disparejo: chorreado desde una esquina y zonas más o menos densas.
  let ch = u.h.w;
  let ang = hash01(vec2i(2, 8), seed) * 6.2831853;
  let ca = cos(ang); let sa = sin(ang);
  let pa = uvImg * aspect;
  let ru = vec2f(ca * pa.x - sa * pa.y, sa * pa.x + ca * pa.y);
  let flow = valueNoise(ru * vec2f(1.5, 18.0), seed + 101u) * 0.6 + valueNoise(pa * 4.0, seed + 103u) * 0.4;
  lum *= 1.0 + flow * 0.3 * ch;

  let stops = log2(max(lum, 1e-6) / 0.18);
  let d = 1.0 / (1.0 + exp(-1.12 * (stops - 1.5163 / 1.12)));
  let shadow = vec3f(0.012, 0.009, 0.007);
  let mid = vec3f(0.19, 0.17, 0.135);
  let high = vec3f(0.74, 0.70, 0.60);
  var col = mix(mix(shadow, mid, smoothstep(0.0, 0.5, d)), high, smoothstep(0.45, 1.0, d));

  // Orilla de la capa: termina irregular, con una franja clara donde el revelador se acumuló.
  let mn = min(rect.z, rect.w);
  let pl = imgLocal / mn;
  let half = rect.zw / mn * 0.5;
  let g = u.o.x;
  let wob = (valueNoise(pl * 5.0, seed + 107u) * 0.012 + valueNoise(pl * 30.0, seed + 109u) * 0.005) * g;
  let rad = 0.03;
  let q = abs(pl - half) - (half - (0.008 + 0.03 * g) - rad);
  let sd = length(max(q, vec2f(0.0))) + min(max(q.x, q.y), 0.0) - rad + wob;
  let coat = 1.0 - smoothstep(-0.003 - 1.0 / mn, 0.003 + 1.0 / mn, sd);
  let rimN = valueNoise(pl * 3.0, seed + 123u);
  let rim = exp(-pow((sd + 0.010 + 0.006 * rimN) / (0.003 + 0.007 * smoothstep(-1.0, 1.5, rimN)), 2.0)) * smoothstep(-0.5, 1.1, rimN) * g;
  col = mix(shadow * 1.5, col + high * rim * 0.16 * (0.4 + ch), coat);

  // Años: el barniz amarillea y aparece óxido, más hacia las orillas.
  let age = u.f.w;
  col *= mix(vec3f(1.0), vec3f(1.0, 0.9, 0.68), age * 0.8);
  let edge = min(min(pl.x, 2.0 * half.x - pl.x), min(pl.y, 2.0 * half.y - pl.y));
  let rs = rustSpots(pl, 1.0 - smoothstep(0.0, 0.09, edge), age, seed);
  col = mix(col, vec3f(0.055, 0.030, 0.016), rs.y * 0.7);
  col = mix(col, mix(vec3f(0.13, 0.052, 0.018), vec3f(0.30, 0.135, 0.045), rs.z), rs.x);

  var v = linearToSrgb(col);
  v += vec3f(grainField(pf, 0.00035, seed)) * 0.012;
  if (u.k.y > 0.0) {
    let dcov = dustCover(pf, seed, u.k.y);
    v = mix(v, vec3f(0.04, 0.035, 0.03), dcov * 0.85);
  }
  return clamp(v, vec3f(0.0), vec3f(1.0));
}

// Semitono: una plancha de puntos. Devuelve cuánta tinta cae en este píxel (0 a 1).
fn htScreen(p: vec2f, ang: f32, cellPx: f32, area: f32) -> f32 {
  let ca = cos(ang); let sa = sin(ang);
  let q = vec2f(ca * p.x + sa * p.y, -sa * p.x + ca * p.y) / cellPx;
  let s = 0.5 - 0.25 * (cos(6.2831853 * q.x) + cos(6.2831853 * q.y));
  // Umbral que hace que la parte entintada de la celda sea igual a la cobertura pedida.
  let x = 1.0 - 2.0 * area;
  let t = 0.5 - 0.5 * sign(x) * pow(abs(x), 1.5625);
  let aa = 1.2 / cellPx;
  let ink = 1.0 - smoothstep(t - aa, t + aa, s);
  return max(ink * smoothstep(0.0, aa, area), smoothstep(1.0 - aa, 1.0, area));
}

// Cobertura de cada tinta (cian, magenta, amarillo, negro) para un color en luz lineal:
// la vista promedia la luz que refleja cada punto, así que la cobertura se calcula en lineal.
fn htCmyk(v: vec3f, color: f32) -> vec4f {
  let ci = vec3f(0.02, 0.33, 0.76);
  let mi = vec3f(0.76, 0.03, 0.23);
  let yi = vec3f(0.95, 0.79, 0.03);
  // Negro solo en los tonos oscuros (reemplaza parte de las tres tintas de color).
  let dark = 1.0 - pow(max(v.r, max(v.g, v.b)), 1.0 / 2.2);
  let k = smoothstep(0.5, 1.0, dark) * 0.9;
  let t = clamp(v / (1.0 - k * 0.987), vec3f(0.0), vec3f(1.0));
  // Coberturas que, mezcladas como luz, dan el color pedido (las tintas reales no son puras).
  var a = clamp(vec3f(1.0) - t, vec3f(0.0), vec3f(1.0));
  for (var i = 0; i < 5; i++) {
    let fc = vec3f(1.0) - a.x * (vec3f(1.0) - ci);
    let fm = vec3f(1.0) - a.y * (vec3f(1.0) - mi);
    let fy = vec3f(1.0) - a.z * (vec3f(1.0) - yi);
    let r = fc * fm * fy;
    let gr = vec3f(r.r * (1.0 - ci.r) / max(fc.r, 1e-3), r.g * (1.0 - mi.g) / max(fm.g, 1e-3), r.b * (1.0 - yi.b) / max(fy.b, 1e-3));
    a = clamp(a + (r - t) / max(gr, vec3f(1e-3)), vec3f(0.0), vec3f(1.0));
  }
  let mono = clamp((1.0 - dot(v, vec3f(0.2126, 0.7152, 0.0722))) / 0.987, 0.0, 1.0);
  return vec4f(a * color, mix(mono, k, color));
}

fn halftonePath(srcP: vec2f, pf: vec2f, imgLocal: vec2f) -> vec3f {
  let seed = u32(u.c.w);
  let rect = u.imgRect;
  let cellPx = u.q.x * 0.004 * max(rect.z, rect.w);
  // Con puntos de menos de ~3 píxeles (miniaturas, vista chica) se pasa a tono continuo
  // para no producir moiré.
  let fade = smoothstep(2.5, 5.0, cellPx);
  let shift = min(u.q.z * 0.6 * cellPx, 40.0);
  let angles = vec4f(0.2618, 1.3090, 0.0, 0.7854);   // 15°, 75°, 0°, 45°
  var inkLin = array<vec3f, 4>(vec3f(0.02, 0.33, 0.76), vec3f(0.76, 0.03, 0.23), vec3f(0.95, 0.79, 0.03), vec3f(0.013, 0.013, 0.016));
  let gain = u.q.w;

  var paper = mix(vec3f(0.92, 0.90, 0.84), vec3f(0.86, 0.79, 0.62), u.f.w);
  paper += valueNoise(pf * vec2f(900.0, 300.0), seed + 131u) * 0.01 + valueNoise(pf * 2600.0, seed + 133u) * 0.008;
  var col = srgbToLinear(clamp(paper, vec3f(0.0), vec3f(1.0)));

  for (var i = 0; i < 4; i++) {
    if (i < 3 && u.q.y <= 0.0) { continue; }
    let a = hash01(vec2i(i, 17), seed) * 6.2831853;
    let off = vec2f(cos(a), sin(a)) * shift;
    let v = clamp(srcAt(srcP - off) * u.d.w, vec3f(0.0), vec3f(1.0));
    let cmyk = htCmyk(v, u.q.y);
    var area = cmyk[i];
    area = clamp(area + gain * 0.6 * area * (1.0 - area), 0.0, 1.0);
    let ink = mix(area, htScreen(imgLocal - off, angles[i], cellPx, area), fade);
    let dens = 0.88 + 0.12 * (valueNoise(pf * 300.0 + f32(i) * 7.0, seed + 137u) * 0.5 + 0.5);
    col *= mix(vec3f(1.0), inkLin[i], clamp(ink * dens, 0.0, 1.0));
  }
  return clamp(linearToSrgb(col), vec3f(0.0), vec3f(1.0));
}

// Risografía: tintas planas semitransparentes (en luz lineal) de cada combinación.
fn risoInk(pal: u32, i: i32) -> vec3f {
  let pink = vec3f(1.0, 0.064, 0.26);
  let blue = vec3f(0.0, 0.19, 0.52);
  let red = vec3f(0.79, 0.027, 0.027);
  let teal = vec3f(0.0, 0.26, 0.26);
  let yellow = vec3f(1.0, 0.69, 0.0);
  let black = vec3f(0.02, 0.02, 0.025);
  if (pal == 1u) { return select(teal, red, i == 0); }
  if (pal == 2u) { return select(blue, yellow, i == 0); }
  if (pal == 3u) { return select(select(blue, yellow, i == 1), pink, i == 0); }
  if (pal == 4u) { return select(red, black, i == 0); }
  return select(blue, pink, i == 0);
}

fn inv3(m0: vec3f, m1: vec3f, m2: vec3f, b: vec3f) -> vec3f {
  let r0 = cross(m1, m2);
  let r1 = cross(m2, m0);
  let r2 = cross(m0, m1);
  let det = dot(m0, r0);
  return vec3f(dot(r0, b), dot(r1, b), dot(r2, b)) / det;
}

// Cuánta tinta de cada color reproduce mejor el color pedido (tonos en escala perceptual).
fn risoSeparate(t: vec3f, pal: u32, n: i32) -> vec3f {
  let gt = pow(t, vec3f(1.0 / 2.2));
  var a = vec3f(0.3);
  for (var it = 0; it < 6; it++) {
    var f0 = vec3f(1.0) - a.x * (vec3f(1.0) - risoInk(pal, 0));
    var f1 = vec3f(1.0) - a.y * (vec3f(1.0) - risoInk(pal, 1));
    var f2 = vec3f(1.0);
    if (n > 2) { f2 = vec3f(1.0) - a.z * (vec3f(1.0) - risoInk(pal, 2)); }
    let r = max(f0 * f1 * f2, vec3f(1e-4));
    let g = pow(r, vec3f(1.0 / 2.2));
    let dg = g / (2.2 * r);
    let j0 = -r * (vec3f(1.0) - risoInk(pal, 0)) / max(f0, vec3f(1e-3)) * dg;
    let j1 = -r * (vec3f(1.0) - risoInk(pal, 1)) / max(f1, vec3f(1e-3)) * dg;
    var j2 = vec3f(0.0);
    if (n > 2) { j2 = -r * (vec3f(1.0) - risoInk(pal, 2)) / max(f2, vec3f(1e-3)) * dg; }
    let e = gt - g;
    let lam = 1e-3;
    let m0 = vec3f(dot(j0, j0) + lam, dot(j1, j0), dot(j2, j0));
    let m1 = vec3f(dot(j0, j1), dot(j1, j1) + lam, dot(j2, j1));
    let m2 = vec3f(dot(j0, j2), dot(j1, j2), dot(j2, j2) + lam);
    let d = inv3(m0, m1, m2, vec3f(dot(j0, e), dot(j1, e), dot(j2, e)));
    a = clamp(a + d, vec3f(0.0), vec3f(1.0));
  }
  return a;
}

fn risoPath(srcP: vec2f, pf: vec2f, imgLocal: vec2f) -> vec3f {
  let seed = u32(u.c.w);
  let rect = u.imgRect;
  let pal = u32(u.o.w + 0.5);
  var n = 2;
  if (pal == 3u) { n = 3; }
  let cellPx = u.q.x * 0.0018 * max(rect.z, rect.w);
  let fade = smoothstep(1.5, 3.0, cellPx);
  let shift = min(u.q.z * 0.004 * max(rect.z, rect.w), 40.0);
  let uneven = u.q.w;

  var paper = vec3f(0.95, 0.935, 0.89);
  paper += valueNoise(pf * vec2f(900.0, 300.0), seed + 141u) * 0.01 + valueNoise(pf * 2600.0, seed + 143u) * 0.008;
  var col = srgbToLinear(clamp(paper, vec3f(0.0), vec3f(1.0)));

  for (var i = 0; i < 3; i++) {
    if (i >= n) { break; }
    let ang = hash01(vec2i(i, 23), seed) * 6.2831853;
    let off = vec2f(cos(ang), sin(ang)) * shift * select(1.0, 0.0, i == 0);
    let t = clamp(srcAt(srcP - off) * u.d.w, vec3f(0.0), vec3f(1.0));
    let a = risoSeparate(t, pal, n);
    let area = a[i];
    // Grano de tinta: umbral aleatorio con la misma distribución en toda la superficie.
    let p = (imgLocal - off) / cellPx;
    let nz = (0.8 * valueNoise(p, seed + 151u + u32(i)) + 0.6 * valueNoise(p * 2.5, seed + 155u + u32(i))) / 0.79;
    let th = 0.5 * (1.0 + tanh(0.7978 * (nz + 0.0447 * nz * nz * nz)));
    let aa = clamp(0.8 / cellPx, 0.02, 0.3);
    let grainInk = max(smoothstep(th - aa, th + aa, area) * smoothstep(0.0, 0.03, area), smoothstep(0.97, 1.0, area));
    var ink = mix(area, grainInk, fade);
    // Tinta despareja: manchas suaves, bandas del rodillo y puntitos sin tinta.
    let blot = valueNoise(pf * 6.0 + vec2f(f32(i) * 5.0), seed + 161u) * 0.5 + 0.5;
    let band = valueNoise(vec2f(f32(i) * 3.0, pf.y * 9.0), seed + 163u) * 0.5 + 0.5;
    let voids = smoothstep(1.5, 1.9, valueNoise(pf * 1400.0 + vec2f(f32(i) * 11.0), seed + 167u));
    let dens = 1.0 - uneven * (0.07 * blot + 0.06 * smoothstep(0.6, 1.0, band) + 0.8 * voids);
    col *= mix(vec3f(1.0), risoInk(pal, i), clamp(ink * dens, 0.0, 1.0));
  }
  return clamp(linearToSrgb(col), vec3f(0.0), vec3f(1.0));
}

// Placa de color de 1907: la imagen se ve a través de granos de almidón teñidos, uno al azar
// en cada celda. El promedio de los tres tintes es neutro, así de lejos el color es el de la foto.
fn autochromePath(srcP: vec2f, uvImg: vec2f, uvSrc: vec2f, pf: vec2f, imgLocal: vec2f) -> vec3f {
  let seed = u32(u.c.w);
  let rect = u.imgRect;
  let aspect = rect.zw / max(rect.z, rect.w);
  let r = length((uvImg - 0.5) * aspect) / length(aspect * 0.5);
  var c = srcFilm(srcP) * u.d.w;
  let soft = textureSampleLevel(aux2, samp, uvSrc, 0.0).rgb;
  c = mix(c, soft, clamp(u.f.z * (0.55 + 0.6 * r * r), 0.0, 1.0));
  c += textureSampleLevel(aux1, samp, uvSrc, 0.0).rgb * u.f.x * 0.35;
  let tv = u.f.y * 1.15 * r;
  c /= (1.0 + tv * tv) * (1.0 + tv * tv);

  let k = vec3f(1.16, 1.10, 1.02);
  let st = log2(max(c, vec3f(1e-6)) / 0.18) + vec3f(0.12, 0.02, -0.14);
  var film = vec3f(0.010, 0.0095, 0.012) + vec3f(0.80, 0.755, 0.64) / (1.0 + exp(-k * (st - 1.5163 / k)));
  film = dyeSat(film, 1.02);

  // Manchas y orillas de la placa.
  let ch = u.h.w;
  let edge = min(min(imgLocal.x, rect.z - imgLocal.x), min(imgLocal.y, rect.w - imgLocal.y)) / min(rect.z, rect.w);
  let en = valueNoise(pf * 7.0, seed + 181u) * 0.5 + valueNoise(pf * 30.0, seed + 183u) * 0.2;
  let band = 1.0 - smoothstep(0.0, 0.035 + 0.03 * max(en + 0.5, 0.0), edge);
  film = mix(film, film * vec3f(0.62, 0.85, 0.72) + vec3f(0.004, 0.018, 0.012), band * ch);
  let spot = smoothstep(1.5, 1.95, valueNoise(pf * 38.0, seed + 185u) + valueNoise(pf * 140.0, seed + 186u) * 0.25 + band * 0.75 - 0.35);
  film = mix(film, film * vec3f(0.35, 0.95, 0.55) + vec3f(0.0, 0.05, 0.02), spot * ch * 0.8);
  film *= 1.0 + 0.07 * ch * valueNoise(pf * 3.0, seed + 187u);

  // Mosaico de granos de almidón teñidos de naranja, verde y violeta.
  let cell = 0.0017 * u.q.x;
  let g = pf / cell;
  let gi = vec2i(floor(g));
  var d1 = 9.0; var d2 = 9.0; var id = 0.0;
  for (var y = -1; y <= 1; y++) {
    for (var x = -1; x <= 1; x++) {
      let q = gi + vec2i(x, y);
      let o = vec2f(hash01(q, seed + 191u), hash01(q, seed + 192u));
      let dq = vec2f(q) + 0.15 + 0.7 * o - g;
      let dd = dot(dq, dq);
      if (dd < d1) { d2 = d1; d1 = dd; id = hash01(q, seed + 193u); }
      else if (dd < d2) { d2 = dd; }
    }
  }
  var dye = select(( select(vec3f(0.59, 0.50, 2.45), vec3f(0.42, 1.68, 0.46), id < 0.70)), vec3f(2.01, 0.69, 0.29), id < 0.33);
  let cpx = cell / u.c.z;
  let vis = smoothstep(0.7, 2.2, cpx);
  let gap = smoothstep(0.02, 0.22, sqrt(d2) - sqrt(d1));
  dye *= mix(0.55, 1.08, gap);
  film *= mix(vec3f(1.0), dye, 0.62 * vis * u.e.y);
  var v = linearToSrgb(film);
  let cl = vec3f(valueNoise(pf / (cell * 3.0), seed + 195u), valueNoise(pf / (cell * 3.0), seed + 196u), valueNoise(pf / (cell * 3.0), seed + 197u));
  v += cl * 0.012 * u.e.y;
  if (u.k.y > 0.0) { v = mix(v, vec3f(0.05), dustCover(pf, seed, u.k.y) * 0.85); }
  return clamp(v, vec3f(0.0), vec3f(1.0));
}

// Cámara de consola: 128 x 112 píxeles, cuatro tonos y trama ordenada de 4 x 4.
fn consolePalette(pal: u32, i: i32) -> vec3f {
  if (pal == 1u) { return select(( select(( select(vec3f(0.73, 0.80, 0.33), vec3f(0.53, 0.65, 0.16), i == 2)), vec3f(0.19, 0.36, 0.17), i == 1)), vec3f(0.06, 0.13, 0.07), i == 0); }
  if (pal == 2u) { return select(( select(( select(vec3f(0.98, 0.91, 0.76), vec3f(0.83, 0.61, 0.38), i == 2)), vec3f(0.47, 0.26, 0.17), i == 1)), vec3f(0.16, 0.09, 0.07), i == 0); }
  if (pal == 3u) { return select(( select(( select(vec3f(0.93, 0.97, 1.0), vec3f(0.47, 0.67, 0.90), i == 2)), vec3f(0.22, 0.27, 0.62), i == 1)), vec3f(0.05, 0.05, 0.22), i == 0); }
  if (pal == 4u) { return select(( select(( select(vec3f(0.88, 0.87, 0.82), vec3f(0.62, 0.62, 0.66), i == 2)), vec3f(0.32, 0.33, 0.44), i == 1)), vec3f(0.13, 0.12, 0.20), i == 0); }
  return select(( select(( select(vec3f(0.97), vec3f(0.68), i == 2)), vec3f(0.35), i == 1)), vec3f(0.05), i == 0);
}

fn consoleTone(cellId: vec2f, cols: vec2f) -> f32 {
  let uvS = (u.b.zw + (cellId + 0.5) / cols * u.imgRect.zw) / u.c.xy;
  return pow(max(dot(textureSampleLevel(aux2, samp, uvS, 0.0).rgb, vec3f(0.35, 0.5, 0.15)), 0.0), 1.0 / 2.2);
}

fn consolePath(uvImg: vec2f) -> vec3f {
  let seed = u32(u.c.w);
  let cols = floor(vec2f(128.0, 112.0) / u.q.x + 0.5);
  let g = uvImg * cols;
  let id = floor(g);
  let cpx = u.imgRect.z / cols.x;
  var t = consoleTone(id, cols);
  // Realce de bordes del sensor de la cámara.
  let av = 0.25 * (consoleTone(id + vec2f(1, 0), cols) + consoleTone(id - vec2f(1, 0), cols) + consoleTone(id + vec2f(0, 1), cols) + consoleTone(id - vec2f(0, 1), cols));
  t += (t - av) * 1.3 * u.h.x;
  t = (t - 0.5) * (0.75 + 0.75 * u.h.w) + 0.5;
  t += (hashGauss(vec2i(id), seed + 201u) * 0.035 + hashGauss(vec2i(i32(id.x), 0), seed + 203u) * 0.018) * u.g.w;
  t -= u.f.y * 0.18 * dot(uvImg - 0.5, uvImg - 0.5) * 4.0;
  let b = vec2i(id) & vec2i(3);
  var m = array<i32, 16>(0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5);
  let th = (f32(m[b.y * 4 + b.x]) + 0.5) / 16.0;
  let lev = clamp(t, 0.0, 0.9999) * 3.0;
  let pal = u32(u.o.w + 0.5);
  let lo = i32(floor(lev));
  let f = fract(lev);
  let a = consolePalette(pal, lo);
  let c2 = consolePalette(pal, min(lo + 1, 3));
  // Con píxeles de menos de dos puntos de pantalla (miniaturas) se muestra el tono continuo.
  let dith = mix(f, step(th, f), smoothstep(1.2, 2.0, cpx));
  let col = mix(a, c2, dith);
  let e = abs(fract(g) - 0.5) * 2.0;
  let grid = smoothstep(1.0 - 2.4 / cpx, 1.0, max(e.x, e.y)) * smoothstep(3.0, 6.0, cpx);
  return mix(col, consolePalette(pal, 3), grid * 0.16);
}

// Hoja negra de álbum.
fn albumPaper(pfo: vec2f, seed: u32) -> vec3f {
  return vec3f(0.115, 0.108, 0.104) + valueNoise(pfo * vec2f(700.0, 260.0), seed + 211u) * 0.012 + valueNoise(pfo * 1500.0, seed + 213u) * 0.012 + valueNoise(pfo * 5.0, seed + 215u) * 0.008;
}

// Copia con orilla dentada sobre la hoja negra de un álbum.
fn decklePaper(gpx: vec2f) -> vec3f {
  let outDims = u.a.zw;
  let L = max(outDims.x, outDims.y);
  let pfo = gpx / L;
  let seed = u32(u.c.w);
  let dims = outDims / L;
  let ed = min(pfo, dims - pfo);
  let e = min(ed.x, ed.y);
  let al = select(pfo.x, pfo.y, ed.x < ed.y);
  let per = 0.0125;
  let w = 0.0165 + 0.0035 * abs(sin(3.14159 * al / per + 0.6 * valueNoise(vec2f(al * 40.0, 0.5), seed + 217u))) + 0.0008 * valueNoise(vec2f(al * 160.0, 3.5), seed + 219u);
  let px = 1.0 / L;
  let inside = smoothstep(w - px, w + px, e);
  let age = u.f.w;
  var paper = mix(vec3f(0.945, 0.935, 0.90), vec3f(0.90, 0.83, 0.68), age) + valueNoise(pfo * vec2f(900.0, 260.0), seed + 61u) * 0.010;
  paper *= 1.0 - 0.10 * (1.0 - smoothstep(0.0, 0.004, e - w));
  let bg = albumPaper(pfo, seed) * (1.0 - 0.55 * exp(-max(w - e, 0.0) / 0.004));
  return clamp(mix(bg, paper, inside), vec3f(0.0), vec3f(1.0));
}

// Papel negro que enmascara la placa de vidrio, con la cinta de tela que la sella.
fn glassMat(gpx: vec2f) -> vec3f {
  let outDims = u.a.zw;
  let L = max(outDims.x, outDims.y);
  let pfo = gpx / L;
  let seed = u32(u.c.w);
  let ed = min(pfo, outDims / L - pfo);
  let e = min(ed.x, ed.y);
  var col = vec3f(0.055, 0.050, 0.047) + valueNoise(pfo * vec2f(600.0, 240.0), seed + 221u) * 0.008;
  let tape = 1.0 - smoothstep(0.016, 0.0165 + 1.0 / L, e + 0.0008 * valueNoise(pfo * 60.0, seed + 223u));
  let weave = 0.5 + 0.25 * (sin(gpx.x / L * 2600.0) + sin(gpx.y / L * 2600.0));
  col = mix(col, vec3f(0.135, 0.115, 0.095) * (0.85 + 0.3 * weave) + valueNoise(pfo * 40.0, seed + 225u) * 0.01, tape);
  return clamp(col, vec3f(0.0), vec3f(1.0));
}

// Placa de hierro alrededor de la imagen: laca negra con brillo leve, rayas finas y óxido.
fn plateFrame(gpx: vec2f) -> vec3f {
  let outDims = u.a.zw;
  let pfo = gpx / max(outDims.x, outDims.y);
  let seed = u32(u.c.w);
  var col = vec3f(0.12, 0.10, 0.085);
  col += vec3f(0.035) * (1.0 - smoothstep(0.0, 0.9, length(pfo - vec2f(0.2, 0.1))));
  col += valueNoise(pfo * vec2f(9.0, 420.0), seed + 115u) * 0.004 + valueNoise(pfo * 900.0, seed + 117u) * 0.008 + valueNoise(pfo * 5.0, seed + 118u) * 0.008;
  let edge = min(min(gpx.x, outDims.x - gpx.x), min(gpx.y, outDims.y - gpx.y)) / max(outDims.x, outDims.y);
  let age = u.f.w;
  let rs = rustSpots(pfo * 1.1 + 3.7, 1.0 - smoothstep(0.0, 0.03, edge), age, seed);
  col = mix(col, vec3f(0.24, 0.17, 0.12), rs.y * 0.6);
  col = mix(col, mix(vec3f(0.36, 0.22, 0.13), vec3f(0.56, 0.38, 0.22), rs.z), rs.x);
  return clamp(col, vec3f(0.0), vec3f(1.0));
}

// VHS: amplía el cuadro de video y agrega la estructura de líneas.
fn vhsPath(uvImg: vec2f, gpx: vec2f) -> vec3f {
  if (u.n.x > 0.5) {
    var v = crtDisplay(uvImg, gpx);
    v += hashGauss(vec2i(gpx), u32(u.c.w) + 101u) * 0.008 * u.g.w;
    return clamp(v, vec3f(0.0), vec3f(1.0));
  }
  var v = textureSampleLevel(aux0, samp, uvImg, 0.0).rgb;
  let lines = f32(textureDimensions(aux0).y);
  let scale = u.imgRect.w / lines;
  let scan = clamp((scale - 1.5) / 2.0, 0.0, 1.0);
  let w = 0.5 + 0.5 * cos(6.2831853 * uvImg.y * lines);
  v *= 1.0 - 0.08 * w * scan;
  v += hashGauss(vec2i(gpx), u32(u.c.w) + 101u) * 0.008 * u.g.w;
  return clamp(v, vec3f(0.0), vec3f(1.0));
}

// CCD: amplía la imagen de la cámara (ya comprimida en JPEG).
fn ccdPath(uvImg: vec2f) -> vec3f {
  var v = textureSampleLevel(aux0, samp, uvImg, 0.0).rgb;
  let aspect = u.imgRect.zw / max(u.imgRect.z, u.imgRect.w);
  let r = length((uvImg - 0.5) * aspect) / length(aspect * 0.5);
  let tv = (0.25 + 0.5 * u.f.y) * r;
  v *= 1.0 / (1.0 + tv * tv);
  return v;
}

// Marco de papel de la instantánea, con textura y una sombra leve junto a la foto.
fn frameColor(gpx: vec2f) -> vec3f {
  let outDims = u.a.zw;
  let pfo = gpx / max(outDims.x, outDims.y);
  let seed = u32(u.c.w);
  var paper = vec3f(0.925, 0.92, 0.895);
  paper += (valueNoise(pfo / 0.004, seed + 41u) * 0.010 + valueNoise(pfo / 0.0009, seed + 43u) * 0.006);
  let r = u.imgRect;
  let dd = max(max(r.xy - gpx, gpx - (r.xy + r.zw)), vec2f(0.0));
  let dist = length(dd);
  paper *= 1.0 - 0.10 * exp(-dist / (0.006 * outDims.x));
  paper *= mix(vec3f(1.0), vec3f(1.0, 0.95, 0.82), u.f.w * 0.7);
  return clamp(paper, vec3f(0.0), vec3f(1.0));
}


// Margen de papel de una copia antigua: blanco que amarillea, fibras y orillas gastadas.
fn printPaper(gpx: vec2f) -> vec3f {
  let outDims = u.a.zw;
  let pfo = gpx / max(outDims.x, outDims.y);
  let seed = u32(u.c.w);
  let age = u.f.w;
  var paper = vec3f(0.95, 0.945, 0.925);
  paper += valueNoise(pfo * vec2f(900.0, 260.0), seed + 61u) * 0.012 + valueNoise(pfo / 0.0009, seed + 43u) * 0.008;
  // Manchas de amarilleo y orillas más oscuras con los años.
  let edge = min(min(gpx.x, outDims.x - gpx.x), min(gpx.y, outDims.y - gpx.y)) / max(outDims.x, outDims.y);
  let blot = valueNoise(pfo * 6.0, seed + 71u) * 0.5 + 0.5;
  let yellow = clamp(age * (0.55 + 0.45 * blot) + age * (1.0 - smoothstep(0.0, 0.03, edge)) * 0.6, 0.0, 1.0);
  paper *= mix(vec3f(1.0), vec3f(0.98, 0.90, 0.72), yellow);
  // Orilla desgastada: el papel pierde el blanco en el corte.
  let wornEdge = 1.0 - smoothstep(0.0, 0.0025 + 0.002 * (valueNoise(pfo * 80.0, seed + 73u) * 0.5 + 0.5), edge);
  paper *= 1.0 - 0.12 * wornEdge;
  // Leve sombra donde termina la emulsión.
  let r = u.imgRect;
  let dd = max(max(r.xy - gpx, gpx - (r.xy + r.zw)), vec2f(0.0));
  paper *= 1.0 - 0.05 * exp(-length(dd) / (0.002 * outDims.x));
  return clamp(paper, vec3f(0.0), vec3f(1.0));
}

// Borde de película Super 8: base negra (película reversible), una perforación por cuadro
// en un solo lado y el borde de los cuadros vecinos.
fn super8Rebate(gpx: vec2f) -> vec3f {
  let r = u.imgRect;
  let s = max(r.z, r.w) / 5.79;               // píxeles por milímetro
  let landscape = r.z >= r.w;
  var along = gpx.y / s;
  var across = gpx.x / s;
  var imgStart = r.y / s;
  var imgLen = r.w / s;
  var acrossImg = vec2f(r.x, r.x + r.z) / s;
  if (!landscape) {
    along = gpx.x / s; across = gpx.y / s;
    imgStart = r.x / s; imgLen = r.z / s;
    acrossImg = vec2f(r.y, r.y + r.w) / s;
  }
  let seed = u32(u.c.w);
  let aa = 1.0 / s;
  var col = vec3f(0.022, 0.019, 0.017) + valueNoise(vec2f(along, across) * 3.0, seed + 93u) * 0.006;
  // Cuadros vecinos: más allá de la línea entre cuadros asoma su imagen, muy oscura.
  let inAcross = smoothstep(acrossImg.x - aa, acrossImg.x + aa, across) * (1.0 - smoothstep(acrossImg.y - aa, acrossImg.y + aa, across));
  let beyond = max(1.0 - smoothstep(imgStart - 0.224 - aa, imgStart - 0.224 + aa, along),
                   smoothstep(imgStart + imgLen + 0.224 - aa, imgStart + imgLen + 0.224 + aa, along));
  col = mix(col, vec3f(0.05, 0.038, 0.028), inAcross * beyond);
  // Perforaciones en las líneas entre cuadros, a 0,51 mm de la orilla.
  let pa = min(abs(along - (imgStart - 0.112)), abs(along - (imgStart + imgLen + 0.112)));
  let q = vec2f(abs(across - 0.965), pa) - vec2f(0.455 - 0.12, 0.57 - 0.12);
  let dh = length(max(q, vec2f(0.0))) + min(max(q.x, q.y), 0.0) - 0.12;
  col = mix(col, vec3f(0.93, 0.90, 0.82), 1.0 - smoothstep(-aa, aa, dh));
  return col;
}

// Borde de película de 35 mm: base oscura, perforaciones y números de cuadro en el margen.
fn filmRebate(gpx: vec2f) -> vec3f {
  let r = u.imgRect;
  let outDims = u.a.zw;
  let s = max(r.z, r.w) / 36.0;               // píxeles por milímetro
  let landscape = r.z >= r.w;
  var along = gpx.x / s;
  var across = gpx.y / s;
  var acrossTotal = outDims.y / s;
  var imgStart = r.x / s;
  var imgLen = r.z / s;
  if (!landscape) {
    along = gpx.y / s; across = gpx.x / s; acrossTotal = outDims.x / s;
    imgStart = r.y / s; imgLen = r.w / s;
  }
  let seed = u32(u.c.w);
  let aa = 1.0 / s;
  var col = vec3f(0.035, 0.03, 0.028) + valueNoise(vec2f(along, across) * 2.0, seed + 91u) * 0.006;

  // Perforaciones: cada 4,75 mm, de 2,8 x 1,98 mm, a 3 mm de cada orilla.
  let ac = min(across, acrossTotal - across);
  let pitch = 4.75;
  let ph = along - pitch * (floor(along / pitch) + 0.5);
  let q = abs(vec2f(ph, ac - 3.0)) - vec2f(1.4 - 0.5, 0.99 - 0.5);
  let dh = length(max(q, vec2f(0.0))) + min(max(q.x, q.y), 0.0) - 0.5;
  col = mix(col, vec3f(0.82, 0.80, 0.76), 1.0 - smoothstep(-aa, aa, dh));

  // Números de cuadro en la orilla de abajo, entre el borde y las perforaciones.
  if (across > acrossTotal * 0.5) {
    let th = 1.1;
    let tp = vec2f(along, across - (acrossTotal - 1.65)) / th;
    let n = 10u + seed % 25u;
    let x1 = (imgStart + 4.0) / th;
    let x2 = (imgStart + imgLen * 0.5 + 2.0) / th;
    var d = glyphDist(tp - vec2f(x1, 0.0), digitMask(n / 10u), 0.0, true);
    d = min(d, glyphDist(tp - vec2f(x1 + 0.75, 0.0), digitMask(n % 10u), 0.0, true));
    d = min(d, glyphDist(tp - vec2f(x2, 0.0), digitMask(n / 10u), 0.0, true));
    d = min(d, glyphDist(tp - vec2f(x2 + 0.75, 0.0), digitMask(n % 10u), 0.0, true));
    d = min(d, glyphDist(tp - vec2f(x2 + 1.5, 0.0), 0x77u, 0.0, true));
    let pxU = aa / th;
    let txt = 1.0 - smoothstep(0.08 - pxU, 0.08 + pxU, d);
    col = mix(col, vec3f(0.85, 0.55, 0.2), txt * 0.85);
  }
  return col;
}

@fragment
fn fs(@builtin(position) pos: vec4f) -> @location(0) vec4f {
  let gpx = u.a.xy + pos.xy;
  let fx = u32(u.d.x + 0.5);
  let seed = u32(u.c.w);
  let rect = u.imgRect;
  var outc: vec3f;

  var inImg = all(gpx >= rect.xy) && all(gpx < rect.xy + rect.zw);
  let border = u.k.z > 0.5;
  if (border && inImg) {
    // Esquinas levemente redondeadas de la ventanilla de la cámara.
    var rad = 0.4 * max(rect.z, rect.w) / 36.0;
    if (u.o.y > 0.5) { rad = 0.25 * max(rect.z, rect.w) / 5.79; }
    if (u.o.z > 0.5 || fx == FX_CAJON || fx == FX_PLACA || fx == FX_ESCENA) { rad = 0.0; }
    let q = abs(gpx - (rect.xy + rect.zw * 0.5)) - (rect.zw * 0.5 - rad);
    inImg = length(max(q, vec2f(0.0))) <= rad;
  }
  if (!inImg) {
    if (fx == FX_PRINT) {
      outc = printPaper(gpx);
    } else if (fx == FX_ESCENA) {
      outc = vec3f(0.012);   // franjas negras
    } else if (fx == FX_CAJON) {
      outc = decklePaper(gpx);
    } else if (fx == FX_PLACA) {
      outc = glassMat(gpx);
    } else {
      if (border && u.o.z > 0.5) {
        outc = plateFrame(gpx);
      } else if (border && u.o.y > 0.5) {
        outc = super8Rebate(gpx);
      } else {
        outc = select(frameColor(gpx), filmRebate(gpx), border);
      }
    }
  } else {
    let imgLocal = gpx - rect.xy;
    var srcP = imgLocal + u.b.zw;
    if (fx == FX_PEZ) { srcP = fishMap(imgLocal).xy + u.b.zw; }
    let uvImg = imgLocal / rect.zw;
    let uvSrc = srcP / u.c.xy;
    let pf = imgLocal * u.c.z;
    var res: vec3f;
    if (fx == FX_VHS || fx == FX_CRT || fx == FX_NOCHE) {
      res = vhsPath(uvImg, gpx);
    } else if (fx == FX_CCD) {
      res = ccdPath(uvImg);
    } else if (fx == FX_RISO) {
      res = risoPath(srcP, pf, imgLocal);
    } else if (fx == FX_HALFTONE) {
      res = halftonePath(srcP, pf, imgLocal);
    } else if (fx == FX_PLACA) {
      res = autochromePath(srcP, uvImg, uvSrc, pf, imgLocal);
    } else if (fx == FX_CONSOLA) {
      res = consolePath(uvImg);
    } else if (fx == FX_TINTYPE) {
      res = tintypePath(srcP, uvImg, uvSrc, pf, imgLocal);
    } else {
      res = filmPath(fx, srcP, uvImg, uvSrc, pf, imgLocal);
    }
    let o = linearToSrgb(srcAt(srcP));
    outc = mix(o, res, u.d.y);
    if (gpx.x < u.d.z * u.a.z) {
      outc = o;
    }
  }
  if (u.d.z > 0.0 && abs(gpx.x - u.d.z * u.a.z) < 1.0) {
    outc = vec3f(0.92);
  }

  let dz = (hash01(vec2i(gpx), seed ^ 0xabcdefu) - hash01(vec2i(gpx), seed ^ 0x123457u)) / 255.0;
  return vec4f(clamp(outc + dz, vec3f(0.0), vec3f(1.0)), 1.0);
}
