// VHS: la imagen se lleva a resolución de video (480 líneas) y se procesa línea por línea,
// como pasaba en la cinta. El pase final solo la amplía; así los mosaicos no cambian nada.
// En estos pases u.a.zw es el tamaño del cuadro de video.

@group(0) @binding(1) var samp: sampler;
@group(0) @binding(2) var src: texture_2d<f32>;

// Pase 1: imagen a 480 líneas, gamma de video, texto en pantalla y paso a YIQ.
@fragment
fn vhsPrep(@builtin(position) pos: vec4f) -> @location(0) vec4f {
  let dims = u.a.zw;
  let uv = pos.xy / dims;
  var v = linearToSrgb(textureSampleLevel(src, samp, uv, 0.0).rgb * u.d.w);

  if (u.date.w > 0.5) {
    let ch = dims.y * 0.052;
    let px = 1.0 / ch;
    // "PLAY" arriba a la izquierda, con el triángulo de reproducción.
    let pPlay = (pos.xy - vec2f(dims.x * 0.07, dims.y * 0.075)) / ch;
    var play = array<u32, 4>(0x73u, 0x38u, 0x77u, 0x6Eu);
    var d = 1e5;
    for (var i = 0u; i < 4u; i++) {
      d = min(d, glyphDist(pPlay - vec2f(f32(i) * 0.82, 0.0), play[i], 0.0, true));
    }
    let tp = pPlay - vec2f(4.0 * 0.82 + 0.35, 0.0);
    let tri = max(-tp.x, abs(tp.y - 0.5) - 0.5 * (1.0 - tp.x / 0.75)) * 0.8;
    d = min(d, max(tri, 0.0));
    // Fecha abajo a la izquierda: día, mes, año.
    let pDate = (pos.xy - vec2f(dims.x * 0.07, dims.y * 0.86)) / ch;
    d = min(d, dateDist(pDate, u32(u.date.z), u32(u.date.y), u32(u.date.x) % 100u, 0.0, true));
    // Relleno del triángulo: distancia 0 dentro; el contorno oscuro rodea todo el texto.
    let core = 1.0 - smoothstep(0.06 - px, 0.06 + px, d);
    let shadow = 1.0 - smoothstep(0.09, 0.2, d);
    v = mix(v, vec3f(0.04), shadow * 0.55);
    v = mix(v, vec3f(0.97), core);
  }

  let y = dot(v, vec3f(0.299, 0.587, 0.114));
  let i = dot(v, vec3f(0.596, -0.274, -0.322));
  let q = dot(v, vec3f(0.211, -0.523, 0.312));
  return vec4f(y, i, q, 1.0);
}

fn rowLoad(x: f32, y: i32) -> vec3f {
  let w = i32(textureDimensions(src).x);
  let xf = clamp(x - 0.5, 0.0, f32(w - 1));
  let x0 = i32(floor(xf));
  let x1 = min(x0 + 1, w - 1);
  let a = textureLoad(src, vec2i(x0, y), 0).rgb;
  let b = textureLoad(src, vec2i(x1, y), 0).rgb;
  return mix(a, b, xf - f32(x0));
}

// Pase 2: ancho de banda de la cinta, realce de bordes, ruido, tracking y pérdidas.
@fragment
fn vhsLine(@builtin(position) pos: vec4f) -> @location(0) vec4f {
  let dims = u.a.zw;
  let seed = u32(u.c.w);
  let noise = u.g.w;
  let bleed = max(u.g.y, 0.05);
  let sc = dims.x / 640.0;
  let yi = i32(pos.y);
  let yf = f32(yi);

  // Inestabilidad horizontal de cada línea.
  var off = (hashGauss(vec2i(0, yi), seed) * 0.3 + valueNoise(vec2f(0.5, yf * 0.07), seed + 3u) * 0.9) * noise * sc;
  // Banda de tracking: líneas desplazadas y con ruido cerca del borde inferior.
  let bandY = dims.y * (0.80 + 0.08 * hash01(vec2i(7, 7), seed));
  let band = exp(-pow((yf - bandY) / (dims.y * 0.018), 2.0)) * u.g.z;
  off += band * (5.0 + 12.0 * hash01(vec2i(3, yi), seed)) * sc;
  // Cambio de cabezal en las últimas líneas.
  let hs = smoothstep(dims.y * 0.975, dims.y, yf);
  off += hs * 12.0 * sc;
  let x = pos.x - off;

  // Luminancia: algo borrosa y con realce de bordes horizontal.
  let s1 = 0.9 * sc;
  let s2 = 2.8 * sc;
  var yb = 0.0; var wb = 0.0; var yw = 0.0; var ww = 0.0;
  let r2 = i32(ceil(s2 * 2.5));
  for (var k = -r2; k <= r2; k++) {
    let t = rowLoad(x + f32(k), yi).x;
    let w1 = exp(-f32(k * k) / (2.0 * s1 * s1));
    let w2 = exp(-f32(k * k) / (2.0 * s2 * s2));
    yb += t * w1; wb += w1;
    yw += t * w2; ww += w2;
  }
  yb /= wb; yw /= ww;
  var Y = yb + 0.9 * u.h.x * (yb - yw);

  // Color: muy poco ancho de banda (~40 muestras por línea) y desfasado a la derecha.
  let sc3 = 5.5 * sc * bleed;
  let delay = 2.5 * sc * bleed;
  let rc = i32(ceil(sc3 * 2.5));
  var iq = vec2f(0.0); var wc = 0.0;
  for (var k = -rc; k <= rc; k++) {
    let w = exp(-f32(k * k) / (2.0 * sc3 * sc3));
    iq += rowLoad(x - delay + f32(k), yi).yz * w;
    wc += w;
  }
  iq = iq / wc * 0.85;

  // Ruido de cinta: en franjas horizontales, más marcado en el color.
  Y += (valueNoise(vec2f(pos.x / (3.0 * sc), yf), seed + 7u) * 0.7 + hashGauss(vec2i(pos.xy), seed + 9u) * 0.4) * 0.022 * noise;
  iq += vec2f(valueNoise(vec2f(pos.x / (40.0 * sc), yf * 0.5), seed + 11u),
              valueNoise(vec2f(pos.x / (40.0 * sc), yf * 0.5), seed + 13u)) * 0.022 * noise;
  Y += band * hashGauss(vec2i(pos.xy), seed + 15u) * 0.25;
  Y += hs * hashGauss(vec2i(pos.xy), seed + 19u) * 0.15;

  // Pérdidas de señal: trazos blancos cortos.
  if (hash01(vec2i(1, yi), seed + 17u) < 0.01 * noise) {
    let start = hash01(vec2i(2, yi), seed + 17u) * dims.x;
    let len = (15.0 + 60.0 * hash01(vec2i(4, yi), seed + 17u)) * sc;
    let t = (pos.x - start) / len;
    if (t > 0.0 && t < 1.0) {
      Y = mix(Y, 0.95, 0.85 * sin(t * 3.14159));
    }
  }

  var rgb = vec3f(Y + 0.956 * iq.x + 0.621 * iq.y,
                  Y - 0.272 * iq.x - 0.647 * iq.y,
                  Y - 1.106 * iq.x + 1.703 * iq.y);
  rgb = clamp(rgb * 0.94 + vec3f(0.03), vec3f(0.0), vec3f(1.0));
  return vec4f(rgb, 1.0);
}
