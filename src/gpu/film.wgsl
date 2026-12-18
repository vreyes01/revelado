// Emulsión "Retrato 400": negativo color suave, piel cálida, sombras algo frías.
// Orden físico: exposición y balance -> lente (viñeta) -> halación y difusión
// (luz que vuelve a exponer la película) -> curva de la película -> escaneo -> grano.
// Todo se define en "unidades de cuadro" (lado largo = 1), así la vista previa,
// la lupa al 100 % y la exportación por mosaicos dan el mismo resultado.

struct FilmU {
  origin: vec2f,     // píxel global de la esquina del mosaico, en la escala de este render
  dims: vec2f,       // tamaño total de la imagen en la escala de este render
  pxFrame: f32,      // tamaño de un píxel en unidades de cuadro (1 / lado largo)
  seed: f32,
  intensity: f32,    // mezcla con la original (0..1)
  split: f32,        // comparación: a la izquierda de esta fracción se ve la original
  exposure: f32,     // multiplicador lineal
  temperature: f32,  // -1 frío .. 1 cálido
  grain: f32,        // cantidad de grano
  grainSize: f32,    // multiplicador del tamaño del grano
  halation: f32,
  bloom: f32,
  vignette: f32,
  _pad: f32,
}

@group(0) @binding(0) var<uniform> u: FilmU;
@group(0) @binding(1) var samp: sampler;
@group(0) @binding(2) var src: texture_2d<f32>;     // sRGB: textureLoad devuelve luz lineal
@group(0) @binding(3) var halMap: texture_2d<f32>;
@group(0) @binding(4) var bloomMap: texture_2d<f32>;

// Curva característica por canal: logística sobre pasos de exposición.
// k = contraste, shift = desplazamiento en pasos; el gris medio (0.18) se conserva.
fn filmCurve(x: vec3f) -> vec3f {
  let stops = log2(max(x, vec3f(1e-6)) / 0.18);
  let k = vec3f(0.92, 0.90, 0.88);
  let shift = vec3f(0.05, 0.0, -0.05);
  let x0 = 1.5163 / k;
  let l = 1.0 / (1.0 + exp(-k * (stops + shift - x0)));
  let lift = vec3f(0.0055, 0.0065, 0.0085);   // negros levantados del escaneo, levemente fríos
  let top = vec3f(0.975, 0.97, 0.96);    // blancos de papel, levemente cálidos
  return lift + (top - lift) * l;
}

// Una octava de grano. Si el grano es más chico que el píxel, se promedia:
// la amplitud baja en proporción (celda / píxel), como al reducir un escaneo.
fn grainOctave(pf: vec2f, cell: f32, seed: u32) -> f32 {
  let c = max(cell, u.pxFrame);
  let a = min(1.0, cell / u.pxFrame);
  return a * valueNoise(pf / c - 0.5, seed);
}

fn grainField(pf: vec2f, cell: f32, seed: u32) -> f32 {
  return 1.25 * grainOctave(pf, cell, seed) + 0.55 * grainOctave(pf, cell * 0.5, seed ^ 0x51ed27u);
}

struct Out { @location(0) color: vec4f }

@fragment
fn fs(@builtin(position) pos: vec4f) -> Out {
  let local = vec2i(pos.xy);
  let gpx = u.origin + pos.xy;                  // píxel global (centro)
  let uvFull = gpx / u.dims;                    // 0..1 sobre la imagen entera
  let pf = gpx * u.pxFrame;                     // posición en unidades de cuadro
  let seed = u32(u.seed);

  let orig = textureLoad(src, local, 0).rgb;    // luz lineal
  // Una foto de 8 bits corta las luces en 1.0, pero en la escena eran más brillantes.
  // Se recupera algo de ese rango para que el hombro de la película lo comprima con suavidad.
  let hl = smoothstep(0.55, 1.0, luma(orig));
  var c = orig * (1.0 + 3.0 * hl * hl) * u.exposure;

  // Balance de blancos simple, conservando la luminancia.
  let wb = vec3f(1.0 + 0.12 * u.temperature, 1.0, 1.0 - 0.12 * u.temperature);
  c *= wb / luma(wb);

  // Lente: caída de luz tipo cos^4 respecto del centro.
  let aspect = u.dims / max(u.dims.x, u.dims.y);
  let d = (uvFull - 0.5) * aspect;
  let r = length(d) / length(aspect * 0.5);
  let t = u.vignette * 1.1 * r;
  c *= 1.0 / ((1.0 + t * t) * (1.0 + t * t));

  // Halación: luz que rebota detrás de la película y vuelve a exponer la capa roja.
  let hal = textureSampleLevel(halMap, samp, uvFull, 0.0).r;
  c += vec3f(1.0, 0.30, 0.07) * hal * u.halation * 1.6;
  // Difusión dentro de la emulsión y la lente.
  let blm = textureSampleLevel(bloomMap, samp, uvFull, 0.0).rgb;
  c += blm * u.bloom * 0.25;

  // Película + escaneo.
  var film = filmCurve(c);
  let lf = luma(film);
  film = max(mix(vec3f(lf), film, 0.92), vec3f(0.0));   // saturación algo contenida

  // Grano en espacio perceptual, más visible en medios tonos.
  var v = linearToSrgb(film);
  let vl = dot(v, vec3f(0.2126, 0.7152, 0.0722));
  let bell = 0.3 + 2.8 * vl * (1.0 - vl);
  let cell = 0.00042 * u.grainSize;             // ~1/2400 del lado largo
  let nL = grainField(pf, cell, seed);
  let nR = grainField(pf, cell * 0.9, seed + 11u);
  let nG = grainField(pf, cell, seed + 23u);
  let nB = grainField(pf, cell * 1.35, seed + 37u);   // la capa azul tiene grano más grande
  let n = vec3f(nL) * 0.75 + vec3f(nR, nG, nB) * 0.4;
  v += n * (0.028 * u.grain * bell);

  // Mezcla con la original y comparación antes/después.
  let o = linearToSrgb(orig);
  var outc = mix(o, clamp(v, vec3f(0.0), vec3f(1.0)), u.intensity);
  if (uvFull.x < u.split) {
    outc = o;
  }
  if (u.split > 0.0 && abs(gpx.x - u.split * u.dims.x) < 1.0) {
    outc = vec3f(0.92);
  }

  // Tramado triangular antes de pasar a 8 bits: evita bandas en degradados.
  let dz = (hash01(vec2i(gpx), seed ^ 0xabcdefu) - hash01(vec2i(gpx), seed ^ 0x123457u)) / 255.0;
  return Out(vec4f(clamp(outc + dz, vec3f(0.0), vec3f(1.0)), 1.0));
}
