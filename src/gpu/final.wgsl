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
}

fn emulsion(fx: u32) -> Emul {
  var e: Emul;
  // Retrato 400: negativo suave, piel cálida, sombras algo frías.
  e.k = vec3f(0.92, 0.90, 0.88); e.shift = vec3f(0.05, 0.0, -0.05);
  e.lift = vec3f(0.0055, 0.0065, 0.0085); e.top = vec3f(0.975, 0.97, 0.96);
  e.sat = 0.92; e.grainCell = 0.00042; e.grainAmt = 1.0; e.mono = 0.0;
  e.halTint = vec3f(1.0, 0.30, 0.07); e.halGain = 1.6;
  e.shadowTint = vec3f(1.0); e.highTint = vec3f(1.0); e.vig = 1.0;
  if (fx == FX_PLATA) {
    // Plata 400: blanco y negro pancromático, grano de plata marcado, base con antihalo.
    e.k = vec3f(1.06); e.shift = vec3f(0.0);
    e.lift = vec3f(0.012); e.top = vec3f(0.965);
    e.sat = 0.0; e.grainCell = 0.00055; e.grainAmt = 1.3; e.mono = 1.0;
    e.halTint = vec3f(0.9); e.halGain = 0.6;
  } else if (fx == FX_INSTANT) {
    // Instantánea: positivo directo, negros levantados y fríos, luces cremosas.
    e.k = vec3f(0.80, 0.79, 0.74); e.shift = vec3f(0.06, 0.02, -0.03);
    e.lift = vec3f(0.032, 0.042, 0.050); e.top = vec3f(0.93, 0.915, 0.86);
    e.sat = 0.80; e.grainCell = 0.0003; e.grainAmt = 0.55;
    e.halTint = vec3f(1.0, 0.55, 0.3); e.halGain = 0.8;
    e.shadowTint = vec3f(0.90, 1.0, 1.05); e.highTint = vec3f(1.04, 1.0, 0.92); e.vig = 0.8;
  } else if (fx == FX_DESECHABLE) {
    // Película de consumo 400 en cámara desechable: saturada y con sombras verdosas.
    e.k = vec3f(0.98, 0.97, 0.92); e.shift = vec3f(0.03, 0.05, -0.04);
    e.lift = vec3f(0.010, 0.015, 0.012); e.top = vec3f(0.97, 0.965, 0.935);
    e.sat = 1.08; e.grainCell = 0.0006; e.grainAmt = 1.35;
    e.halTint = vec3f(1.0, 0.32, 0.08); e.halGain = 1.4;
    e.shadowTint = vec3f(0.95, 1.03, 0.98); e.highTint = vec3f(1.03, 1.0, 0.95); e.vig = 1.2;
  }
  return e;
}

fn filmCurve(x: vec3f, e: Emul) -> vec3f {
  let stops = log2(max(x, vec3f(1e-6)) / 0.18);
  let x0 = 1.5163 / e.k;
  let l = 1.0 / (1.0 + exp(-e.k * (stops + e.shift - x0)));
  return e.lift + (e.top - e.lift) * l;
}

fn grainOctave(pf: vec2f, cell: f32, seed: u32) -> f32 {
  let px = u.c.z;
  let c = max(cell, px);
  let a = min(1.0, cell / px);
  return a * valueNoise(pf / c - 0.5, seed);
}

fn grainField(pf: vec2f, cell: f32, seed: u32) -> f32 {
  return 1.25 * grainOctave(pf, cell, seed) + 0.55 * grainOctave(pf, cell * 0.5, seed ^ 0x51ed27u);
}

// Película (color o blanco y negro), instantánea y desechable.
fn filmPath(fx: u32, srcP: vec2f, uvImg: vec2f, uvSrc: vec2f, pf: vec2f, imgLocal: vec2f) -> vec3f {
  let e = emulsion(fx);
  let seed = u32(u.c.w);
  let exposure = u.d.w;
  let rect = u.imgRect;

  let aspect = rect.zw / max(rect.z, rect.w);
  let dv = (uvImg - 0.5) * aspect;
  let r = length(dv) / length(aspect * 0.5);

  var orig = srcAt(srcP);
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

  // Lente blando: hacia las esquinas en la desechable, parejo en la instantánea.
  if (u.f.z > 0.0) {
    let soft = textureSampleLevel(aux2, samp, uvSrc, 0.0).rgb * wb / luma(wb);
    var w = u.f.z * 0.55;
    if (fx == FX_DESECHABLE) { w = u.f.z * 0.9 * smoothstep(0.25, 1.0, r); }
    c = mix(c, soft, clamp(w, 0.0, 1.0));
  }

  // Flash frontal: centro iluminado, fondo que se apaga.
  if (fx == FX_DESECHABLE && u.g.x > 0.0) {
    c *= mix(1.0, 1.3 * exp(-r * r * 1.7) + 0.18, u.g.x);
  }

  // Viñeta tipo cos^4.
  let tv = u.f.y * 1.1 * r * e.vig;
  c *= 1.0 / ((1.0 + tv * tv) * (1.0 + tv * tv));

  // Halación y difusión.
  let hal = textureSampleLevel(aux0, samp, uvSrc, 0.0).r;
  c += e.halTint * hal * u.e.w * e.halGain;
  c += textureSampleLevel(aux1, samp, uvSrc, 0.0).rgb * u.f.x * 0.25;

  if (e.mono > 0.5) {
    c = vec3f(dot(c, vec3f(0.30, 0.59, 0.11)));
  }

  var film = filmCurve(c, e);
  let lf = luma(film);
  film = max(mix(vec3f(lf), film, e.sat), vec3f(0.0));
  film *= mix(e.shadowTint, e.highTint, smoothstep(0.02, 0.5, lf));

  if (fx == FX_PLATA && u.f.w > 0.0) {
    // Virado sepia: sombras café, luces crema.
    let tint = mix(vec3f(0.62, 0.42, 0.25), vec3f(1.0, 0.94, 0.82), smoothstep(0.0, 0.7, lf));
    film = mix(film, vec3f(lf) * tint * 1.08, u.f.w);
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
  let nL = grainField(pf, cell, seed);
  var n = vec3f(nL);
  if (e.mono < 0.5) {
    let nR = grainField(pf, cell * 0.9, seed + 11u);
    let nG = grainField(pf, cell, seed + 23u);
    let nB = grainField(pf, cell * 1.35, seed + 37u);
    n = vec3f(nL) * 0.75 + vec3f(nR, nG, nB) * 0.4;
  } else {
    n = vec3f(nL * 1.1);
  }
  v += n * (0.028 * u.e.y * e.grainAmt * bell);
  return clamp(v, vec3f(0.0), vec3f(1.0));
}

// VHS: amplía el cuadro de video y agrega la estructura de líneas.
fn vhsPath(uvImg: vec2f, gpx: vec2f) -> vec3f {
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

@fragment
fn fs(@builtin(position) pos: vec4f) -> @location(0) vec4f {
  let gpx = u.a.xy + pos.xy;
  let fx = u32(u.d.x + 0.5);
  let seed = u32(u.c.w);
  let rect = u.imgRect;
  var outc: vec3f;

  let inImg = all(gpx >= rect.xy) && all(gpx < rect.xy + rect.zw);
  if (!inImg) {
    outc = frameColor(gpx);
  } else {
    let imgLocal = gpx - rect.xy;
    let srcP = imgLocal + u.b.zw;
    let uvImg = imgLocal / rect.zw;
    let uvSrc = srcP / u.c.xy;
    let pf = imgLocal * u.c.z;
    var res: vec3f;
    if (fx == FX_VHS) {
      res = vhsPath(uvImg, gpx);
    } else if (fx == FX_CCD) {
      res = ccdPath(uvImg);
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
