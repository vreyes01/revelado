// Mapas de brillo a baja resolución: halación y difusión (bloom).
// Son señales muy suaves, así que calcularlas a baja resolución y
// ampliarlas con filtrado bilineal es indistinguible de hacerlo a tamaño completo,
// y permite exportar por mosaicos sin márgenes.

struct GlowU {
  outSize: vec2f,
  dir: vec2f,       // dirección del desenfoque en texeles (1,0) o (0,1)
  sigma: f32,       // desviación del desenfoque en texeles
  threshold: f32,   // umbral de luces altas, en luz lineal
  exposure: f32,    // multiplicador de exposición
  keepColor: f32,   // 1 = conserva el color (bloom), 0 = solo intensidad (halación)
}

@group(0) @binding(0) var<uniform> gu: GlowU;
@group(0) @binding(1) var samp: sampler;
@group(0) @binding(2) var src: texture_2d<f32>;

// Extrae las luces altas de la imagen reducida (textura sRGB: el muestreo devuelve luz lineal).
@fragment
fn threshold(@builtin(position) pos: vec4f) -> @location(0) vec4f {
  // Se promedian varias muestras por texel: así las luces chicas no se pierden al reducir.
  let n = i32(clamp(ceil(f32(textureDimensions(src).x) / gu.outSize.x * 0.5), 1.0, 4.0));
  var acc = vec3f(0.0);
  for (var y = 0; y < n; y++) {
    for (var x = 0; x < n; x++) {
      let uv = (pos.xy - 0.5 + (vec2f(f32(x), f32(y)) + 0.5) / f32(n)) / gu.outSize;
      let c = textureSampleLevel(src, samp, uv, 0.0).rgb * gu.exposure;
      let l = luma(c);
      let w = smoothstep(gu.threshold, max(gu.threshold + 0.15, 1.0), l);
      acc += select(vec3f(l), c, gu.keepColor > 0.5) * w * (0.5 + 0.5 * w);
    }
  }
  return vec4f(acc / f32(n * n), 1.0);
}

// Desenfoque gaussiano separable.
@fragment
fn blur(@builtin(position) pos: vec4f) -> @location(0) vec4f {
  let size = vec2i(textureDimensions(src));
  let p = vec2i(pos.xy);
  let r = i32(ceil(gu.sigma * 3.0));
  let inv = 1.0 / (2.0 * gu.sigma * gu.sigma);
  var acc = vec3f(0.0);
  var wsum = 0.0;
  for (var i = -r; i <= r; i++) {
    let q = clamp(p + vec2i(gu.dir) * i, vec2i(0), size - 1);
    let w = exp(-f32(i * i) * inv);
    acc += textureLoad(src, q, 0).rgb * w;
    wsum += w;
  }
  return vec4f(acc / wsum, 1.0);
}

// Copia suavizada de la imagen (para lentes blandos y química de instantánea).
@fragment
fn copy(@builtin(position) pos: vec4f) -> @location(0) vec4f {
  let uv = pos.xy / gu.outSize;
  return vec4f(textureSampleLevel(src, samp, uv, 0.0).rgb * gu.exposure, 1.0);
}

// Destello anamórfico: cada luz compacta se estira a lo ancho. Las zonas claras grandes
// (cielo, ventanas) se descuentan comparando con las filas de arriba y abajo.
fn compactLight(p: vec2i, size: vec2i) -> f32 {
  let hi = size - 1;
  let c = textureLoad(src, clamp(p, vec2i(0), hi), 0).r;
  if (c < 0.02) { return 0.0; }
  let a = textureLoad(src, clamp(p + vec2i(0, 5), vec2i(0), hi), 0).r + textureLoad(src, clamp(p - vec2i(0, 5), vec2i(0), hi), 0).r
    + textureLoad(src, clamp(p + vec2i(0, 9), vec2i(0), hi), 0).r + textureLoad(src, clamp(p - vec2i(0, 9), vec2i(0), hi), 0).r;
  return max(c - 0.5 * a, 0.0);
}

@fragment
fn streak(@builtin(position) pos: vec4f) -> @location(0) vec4f {
  let size = vec2i(textureDimensions(src));
  let p = vec2i(pos.xy);
  let r = i32(ceil(gu.sigma * 3.5));
  var acc = 0.0;
  for (var i = -r; i <= r; i++) {
    acc += compactLight(p + vec2i(i, 0), size) * exp(-abs(f32(i)) / gu.sigma);
  }
  return vec4f(vec3f(acc / (2.0 * gu.sigma)), 1.0);
}
