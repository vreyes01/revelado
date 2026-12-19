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
  let uv = pos.xy / gu.outSize;
  let c = textureSampleLevel(src, samp, uv, 0.0).rgb * gu.exposure;
  let l = luma(c);
  let w = smoothstep(gu.threshold, max(gu.threshold + 0.15, 1.0), l);
  let k = w * (0.5 + 0.5 * w);
  let col = select(vec3f(l), c, gu.keepColor > 0.5) * k;
  return vec4f(col, 1.0);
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
