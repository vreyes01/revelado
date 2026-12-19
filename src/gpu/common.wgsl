// Utilidades compartidas: triángulo de pantalla completa, color y ruido.

@vertex
fn vs(@builtin(vertex_index) i: u32) -> @builtin(position) vec4f {
  var p = array<vec2f, 3>(vec2f(-1.0, -1.0), vec2f(3.0, -1.0), vec2f(-1.0, 3.0));
  return vec4f(p[i], 0.0, 1.0);
}

fn srgbToLinear(c: vec3f) -> vec3f {
  let lo = c / 12.92;
  let hi = pow((c + 0.055) / 1.055, vec3f(2.4));
  return select(hi, lo, c <= vec3f(0.04045));
}

fn linearToSrgb(c: vec3f) -> vec3f {
  let x = max(c, vec3f(0.0));
  let lo = x * 12.92;
  let hi = 1.055 * pow(x, vec3f(1.0 / 2.4)) - 0.055;
  return select(hi, lo, x <= vec3f(0.0031308));
}

fn luma(c: vec3f) -> f32 {
  return dot(c, vec3f(0.2126, 0.7152, 0.0722));
}

// Hash entero PCG: rápido y sin patrones visibles.
fn pcg(v: u32) -> u32 {
  let s = v * 747796405u + 2891336453u;
  let w = ((s >> ((s >> 28u) + 4u)) ^ s) * 277803737u;
  return (w >> 22u) ^ w;
}

fn hashU(p: vec2i, seed: u32) -> u32 {
  return pcg(bitcast<u32>(p.x) ^ pcg(bitcast<u32>(p.y) ^ pcg(seed)));
}

fn hash01(p: vec2i, seed: u32) -> f32 {
  return f32(hashU(p, seed)) * (1.0 / 4294967295.0);
}

// Aproximación gaussiana (suma de tres uniformes), media 0 y desviación ~1.
fn hashGauss(p: vec2i, seed: u32) -> f32 {
  // Un hash por punto y dos derivados de él: más barato que tres hashes completos.
  let h1 = hashU(p, seed);
  let h2 = pcg(h1);
  let h3 = pcg(h2);
  return ((f32(h1) + f32(h2) + f32(h3)) * (1.0 / 4294967295.0) - 1.5) * 2.0;
}

// Ruido de valor con interpolación quíntica sobre una grilla de celdas.
fn valueNoise(x: vec2f, seed: u32) -> f32 {
  let i = vec2i(floor(x));
  let f = fract(x);
  let u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
  let a = hashGauss(i, seed);
  let b = hashGauss(i + vec2i(1, 0), seed);
  let c = hashGauss(i + vec2i(0, 1), seed);
  let d = hashGauss(i + vec2i(1, 1), seed);
  return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}
