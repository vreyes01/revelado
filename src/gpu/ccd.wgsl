// Cámara digital compacta de los 2000 con sensor CCD pequeño.
// Se procesa a la resolución de esa cámara (unos 3 megapíxeles) y se comprime
// de verdad en JPEG: transformada DCT en bloques de 8 x 8, cuantización y color 4:2:0.
// En estos pases u.a.zw es el tamaño de la imagen de la cámara (múltiplo de 8).

@group(0) @binding(1) var samp: sampler;
@group(0) @binding(2) var src: texture_2d<f32>;

fn ld(p: vec2i) -> vec3f {
  let dims = vec2i(textureDimensions(src));
  return textureLoad(src, clamp(p, vec2i(0), dims - 1), 0).rgb;
}

// Pase 1: el sensor y el procesamiento de la cámara.
@fragment
fn ccdSensor(@builtin(position) pos: vec4f) -> @location(0) vec4f {
  let p = vec2i(pos.xy);
  let dims = u.a.zw;
  let seed = u32(u.c.w);
  let lin = ld(p) * u.d.w;
  let t = u.e.x;
  var wb = vec3f(1.0 + 0.12 * t, 1.0, 1.0 - 0.12 * t) * vec3f(0.95, 1.0, 1.07);
  wb /= luma(wb);
  var v = linearToSrgb(lin * wb);
  // Contraste digital: luces que se queman de golpe, color con más fuerza.
  v = clamp((v - 0.5) * 1.15 + 0.515, vec3f(0.0), vec3f(1.0));
  let lv = luma(v);
  v = clamp(mix(vec3f(lv), v, 1.12), vec3f(0.0), vec3f(1.0));

  // Borde morado junto a luces quemadas (aberración del lente y del sensor).
  var near = 0.0;
  for (var k = 1; k <= 3; k++) {
    let r = k * 2;
    near = max(near, luma(ld(p + vec2i(r, 0))));
    near = max(near, luma(ld(p - vec2i(r, 0))));
    near = max(near, luma(ld(p + vec2i(0, r))));
    near = max(near, luma(ld(p - vec2i(0, r))));
  }
  let fringe = smoothstep(0.85, 0.98, near * u.d.w) * (1.0 - smoothstep(0.6, 0.9, luma(lin * u.d.w)));
  v = clamp(v + vec3f(0.22, 0.0, 0.32) * fringe * 0.7, vec3f(0.0), vec3f(1.0));

  // Ruido del sensor: sobre todo de color y en las sombras.
  let shadow = pow(1.0 - luma(v), 1.6);
  let n = vec3f(hashGauss(p, seed), hashGauss(p, seed + 1u), hashGauss(p, seed + 2u));
  v += (n * 0.75 + vec3f(hashGauss(p, seed + 3u)) * 0.45) * 0.05 * u.g.w * shadow;

  // Fecha que la cámara imprime en la foto (antes de comprimir, como en la cámara real).
  if (u.date.w > 0.5) {
    let ch = min(dims.x, dims.y) * 0.042;
    let origin = vec2f(dims.x * 0.94 - DATE_WIDTH * ch, dims.y * 0.91 - ch);
    let d = dateDist((pos.xy - origin) / ch, u32(u.date.x) % 100u, u32(u.date.y), u32(u.date.z), 0.0, true);
    let px = 1.0 / ch;
    let core = 1.0 - smoothstep(0.065 - px, 0.065 + px, d);
    v = mix(v, vec3f(1.0, 0.58, 0.12), core);
  }
  return vec4f(clamp(v, vec3f(0.0), vec3f(1.0)), 1.0);
}

// Pase 2: nitidez exagerada y paso a YCbCr con color submuestreado 4:2:0.
@fragment
fn ccdYcc(@builtin(position) pos: vec4f) -> @location(0) vec4f {
  let p = vec2i(pos.xy);
  let c = ld(p);
  let n1 = (ld(p + vec2i(1, 0)) + ld(p - vec2i(1, 0)) + ld(p + vec2i(0, 1)) + ld(p - vec2i(0, 1))) * 0.25;
  let n2 = (ld(p + vec2i(2, 0)) + ld(p - vec2i(2, 0)) + ld(p + vec2i(0, 2)) + ld(p - vec2i(0, 2))) * 0.25;
  let s = c + u.h.x * (0.9 * (c - n1) + 0.45 * (c - n2));
  let y = dot(s, vec3f(0.299, 0.587, 0.114));
  let b = (p / 2) * 2;
  let cb4 = (ld(b) + ld(b + vec2i(1, 0)) + ld(b + vec2i(0, 1)) + ld(b + vec2i(1, 1))) * 0.25;
  let cb = dot(cb4, vec3f(-0.168736, -0.331264, 0.5));
  let cr = dot(cb4, vec3f(0.5, -0.418688, -0.081312));
  return vec4f(y * 255.0 - 128.0, cb * 255.0, cr * 255.0, 1.0);
}

const PI16: f32 = 0.19634954;

fn cfac(k: i32) -> f32 {
  return select(0.5, 0.35355339, k == 0);
}

// Tablas de cuantización estándar de JPEG (luminancia y color).
var<private> QY: array<f32, 64> = array<f32, 64>(
  16, 11, 10, 16, 24, 40, 51, 61, 12, 12, 14, 19, 26, 58, 60, 55,
  14, 13, 16, 24, 40, 57, 69, 56, 14, 17, 22, 29, 51, 87, 80, 62,
  18, 22, 37, 56, 68, 109, 103, 77, 24, 35, 55, 64, 81, 104, 113, 92,
  49, 64, 78, 87, 103, 121, 120, 101, 72, 92, 95, 98, 112, 100, 103, 99);
var<private> QC: array<f32, 64> = array<f32, 64>(
  17, 18, 24, 47, 99, 99, 99, 99, 18, 21, 26, 66, 99, 99, 99, 99,
  24, 26, 56, 99, 99, 99, 99, 99, 47, 66, 99, 99, 99, 99, 99, 99,
  99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99,
  99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99);

// Pase 3: DCT por filas.
@fragment
fn dctRows(@builtin(position) pos: vec4f) -> @location(0) vec4f {
  let p = vec2i(pos.xy);
  let fu = p.x % 8;
  let base = p.x - fu;
  var acc = vec3f(0.0);
  for (var k = 0; k < 8; k++) {
    acc += ld(vec2i(base + k, p.y)) * cos(f32((2 * k + 1) * fu) * PI16);
  }
  return vec4f(acc * cfac(fu), 1.0);
}

// Pase 4: DCT por columnas y cuantización según la calidad.
@fragment
fn dctColsQuant(@builtin(position) pos: vec4f) -> @location(0) vec4f {
  let p = vec2i(pos.xy);
  let fv = p.y % 8;
  let base = p.y - fv;
  var acc = vec3f(0.0);
  for (var k = 0; k < 8; k++) {
    acc += ld(vec2i(p.x, base + k)) * cos(f32((2 * k + 1) * fv) * PI16);
  }
  acc *= cfac(fv);
  let q = clamp(u.h.y, 5.0, 98.0);
  let scale = select(200.0 - 2.0 * q, 5000.0 / q, q < 50.0);
  let idx = fv * 8 + p.x % 8;
  let qy = max(floor((QY[idx] * scale + 50.0) / 100.0), 1.0);
  let qc = max(floor((QC[idx] * scale + 50.0) / 100.0), 1.0);
  let qv = vec3f(qy, qc, qc);
  return vec4f(round(acc / qv) * qv, 1.0);
}

// Pase 5: DCT inversa por columnas.
@fragment
fn idctCols(@builtin(position) pos: vec4f) -> @location(0) vec4f {
  let p = vec2i(pos.xy);
  let k = p.y % 8;
  let base = p.y - k;
  var acc = vec3f(0.0);
  for (var v = 0; v < 8; v++) {
    acc += cfac(v) * ld(vec2i(p.x, base + v)) * cos(f32((2 * k + 1) * v) * PI16);
  }
  return vec4f(acc, 1.0);
}

// Pase 6: DCT inversa por filas y vuelta a RGB.
@fragment
fn idctRows(@builtin(position) pos: vec4f) -> @location(0) vec4f {
  let p = vec2i(pos.xy);
  let k = p.x % 8;
  let base = p.x - k;
  var acc = vec3f(0.0);
  for (var w = 0; w < 8; w++) {
    acc += cfac(w) * ld(vec2i(base + w, p.y)) * cos(f32((2 * k + 1) * w) * PI16);
  }
  let y = (acc.x + 128.0) / 255.0;
  let cb = acc.y / 255.0;
  let cr = acc.z / 255.0;
  let rgb = vec3f(y + 1.402 * cr, y - 0.344136 * cb - 0.714136 * cr, y + 1.772 * cb);
  return vec4f(clamp(rgb, vec3f(0.0), vec3f(1.0)), 1.0);
}
