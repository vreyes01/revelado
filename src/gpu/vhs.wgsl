// VHS: la imagen se lleva a resolución de video (480 líneas) y se procesa línea por línea,
// como pasaba en la cinta. El pase final solo la amplía; así los mosaicos no cambian nada.
// En estos pases u.a.zw es el tamaño del cuadro de video.

@group(0) @binding(1) var samp: sampler;
@group(0) @binding(2) var src: texture_2d<f32>;

// Dos puntos de la hora, como dos cuadraditos.
fn colonDist(p: vec2f) -> f32 {
  let a = abs(p - vec2f(0.0, 0.3)) - vec2f(0.055);
  let b = abs(p - vec2f(0.0, 0.7)) - vec2f(0.055);
  return min(max(a.x, a.y), max(b.x, b.y)) + 0.055;
}

// Pase 1: imagen a 480 líneas, gamma de video, texto en pantalla y paso a YIQ.
@fragment
fn vhsPrep(@builtin(position) pos: vec4f) -> @location(0) vec4f {
  let dims = u.a.zw;
  let uv = pos.xy / dims;
  // Área de la foto dentro de la fuente (recorte 4:3 si está activo).
  let uvSrc = (u.b.zw + uv * u.imgRect.zw) / u.c.xy;
  var v = linearToSrgb(textureSampleLevel(src, samp, uvSrc, 0.0).rgb * u.d.w);

  let osd = u32(u.m.w + 0.5);
  let seed = u32(u.c.w);
  if (u.d.x > 20.5) {
    // Cámara de video con visión nocturna: luz infrarroja propia, ganancia alta y todo verde.
    let q = (uv - 0.5) * vec2f(dims.x / dims.y, 1.0);
    var lum = 0.0;
    for (var i = 0; i < 9; i++) {
      let o = vec2f(f32(i % 3 - 1), f32(i / 3 - 1)) * 0.0022;
      lum += dot(textureSampleLevel(src, samp, uvSrc + o, 0.0).rgb, vec3f(0.62, 0.30, 0.08)) / 9.0;
    }
    var glow = 0.0;
    for (var i = 0; i < 12; i++) {
      let a = f32(i) * 0.5236;
      let g = textureSampleLevel(src, samp, uvSrc + vec2f(cos(a), sin(a)) * select(0.028, 0.012, i % 2 == 0), 0.0).rgb;
      glow += smoothstep(0.35, 1.0, luma(g)) / 12.0;
    }
    let ir = mix(1.0, 0.12 + 1.5 * exp(-dot(q, q) * 4.2), u.g.x);
    var g = lum * u.d.w * 2.6 * ir + glow * 0.45;
    g = pow(g / (g + 0.42), 0.62) * 1.12;
    let cellN = hashGauss(vec2i(pos.xy / vec2f(1.6, 1.0)), seed + 231u) * 0.6 + valueNoise(pos.xy / 2.6, seed + 233u) * 0.6;
    g += cellN * 0.075 * u.g.w * (1.15 - 0.6 * g);
    g *= 1.0 - 0.35 * smoothstep(0.35, 1.05, length(q));
    g = clamp(g, 0.0, 1.0);
    v = mix(vec3f(0.02, 0.10, 0.045), vec3f(0.62, 1.0, 0.66), g) * (0.12 + 0.88 * g);
  }
  if (osd > 0u) {
    let ch = dims.y * 0.052;
    let px = 1.0 / ch;
    var d = 1e5;
    var red = 1e5;
    let pTop = (pos.xy - vec2f(dims.x * 0.07, dims.y * 0.075)) / ch;
    if (osd == 1u) {
      // "PLAY" con el triángulo de reproducción.
      var play = array<u32, 4>(0x73u, 0x38u, 0x77u, 0x6Eu);
      for (var i = 0u; i < 4u; i++) {
        d = min(d, glyphDist(pTop - vec2f(f32(i) * 0.82, 0.0), play[i], 0.0, true));
      }
      let tp = pTop - vec2f(4.0 * 0.82 + 0.35, 0.0);
      let tri = max(-tp.x, abs(tp.y - 0.5) - 0.5 * (1.0 - tp.x / 0.75)) * 0.8;
      d = min(d, max(tri, 0.0));
    } else {
      // Videocámara grabando: punto rojo, "REC" y la hora.
      red = length(pTop - vec2f(0.3, 0.5)) - 0.32;
      var rec = array<u32, 3>(0x50u, 0x79u, 0x39u);
      for (var i = 0u; i < 3u; i++) {
        d = min(d, glyphDist(pTop - vec2f(0.95 + f32(i) * 0.82, 0.0), rec[i], 0.0, true));
      }
      // La hora sale de la semilla del primer cuadro, así no salta en un video.
      let bseed = u32(u.t.y);
      let hh = (bseed * 37u) % 12u + 1u;
      let mm = ((bseed * 11u + 7u) + u32(u.t.x / 60.0)) % 60u;
      let pT = (pos.xy - vec2f(dims.x * 0.93 - 3.3 * ch, dims.y * 0.075)) / ch;
      d = min(d, glyphDist(pT, digitMask(hh / 10u), 0.0, true));
      d = min(d, glyphDist(pT - vec2f(0.78, 0.0), digitMask(hh % 10u), 0.0, true));
      // En movimiento, los dos puntos parpadean cada medio segundo.
      if (u.t.z < 0.5 || fract(u.t.x) < 0.5) { d = min(d, colonDist(pT - vec2f(1.42, 0.0))); }
      d = min(d, glyphDist(pT - vec2f(1.7, 0.0), digitMask(mm / 10u), 0.0, true));
      d = min(d, glyphDist(pT - vec2f(2.48, 0.0), digitMask(mm % 10u), 0.0, true));
    }
    if (u.date.w > 0.5) {
      let pDate = (pos.xy - vec2f(dims.x * 0.07, dims.y * 0.86)) / ch;
      d = min(d, dateDist(pDate, u32(u.date.z), u32(u.date.y), u32(u.date.x) % 100u, 0.0, true));
    }
    let core = 1.0 - smoothstep(0.06 - px, 0.06 + px, d);
    let shadow = 1.0 - smoothstep(0.09, 0.2, min(d, red));
    v = mix(v, vec3f(0.04), shadow * 0.55);
    v = mix(v, vec3f(0.97), core);
    v = mix(v, vec3f(0.92, 0.08, 0.06), 1.0 - smoothstep(-px, px, red));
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

// Señal compuesta: el color viaja modulado sobre una subportadora encima de la luminancia.
fn compSignal(yiq: vec3f, x: f32, w: f32, ph: f32) -> f32 {
  return yiq.x + yiq.y * cos(w * x + ph) + yiq.z * sin(w * x + ph);
}

// Pase 2: ancho de banda de la cinta, señal compuesta, realce de bordes, ruido, desgaste,
// generaciones de copia, tracking y pérdidas.
@fragment
fn vhsLine(@builtin(position) pos: vec4f) -> @location(0) vec4f {
  let dims = u.a.zw;
  let seed = u32(u.c.w);
  let noise = u.g.w;
  let bleed = max(u.g.y, 0.05);
  let comp = u.m.x;
  let wear = u.m.y;
  let gen = max(u.m.z, 1.0) - 1.0;           // 0 = original
  let sc = dims.x / 640.0;
  let yi = i32(pos.y);
  let yf = f32(yi);

  // Inestabilidad horizontal de cada línea.
  var off = (hashGauss(vec2i(0, yi), seed) * 0.3 + valueNoise(vec2f(0.5, yf * 0.07), seed + 3u) * 0.9) * noise * sc * (1.0 + 0.4 * gen);
  // Cinta gastada: la parte de arriba del cuadro se dobla (falla de base de tiempo).
  let topBand = dims.y * 0.12;
  if (yf < topBand) {
    let t = 1.0 - yf / topBand;
    off += wear * (14.0 + 8.0 * valueNoise(vec2f(yf * 0.2, 1.0), seed + 21u)) * sc * t * t;
  }
  // Banda de tracking: líneas desplazadas y con ruido cerca del borde inferior.
  // La banda de tracking sube despacio por la pantalla cuando hay movimiento.
  let bandY = dims.y * fract(0.80 + 0.08 * hash01(vec2i(7, 7), u32(u.t.y)) - 0.06 * u.t.x);
  let band = exp(-pow((yf - bandY) / (dims.y * 0.018), 2.0)) * u.g.z;
  off += band * (5.0 + 12.0 * hash01(vec2i(3, yi), seed)) * sc;
  // Cambio de cabezal en las últimas líneas.
  // (no en la tele de tubo: ahí la señal llega por antena, no de una cinta).
  let hs = smoothstep(dims.y * 0.975, dims.y, yf) * select(1.0, 0.0, u.d.x > 10.5);
  off += hs * 12.0 * sc;
  let x = pos.x - off;

  // Subportadora de color: ~188 ciclos por línea; la fase se invierte en cada línea.
  let P = 3.4 * sc;
  let wsc = 6.2831853 / P;
  let ph = select(0.0, 3.14159265, (yi % 2) == 1);

  // Luminancia: borrosa, con realce de bordes horizontal; con señal compuesta se separa
  // del color con un filtro simple que deja puntos en los bordes de color.
  let s1 = 0.9 * sc * (1.0 + 0.3 * gen);
  let s2 = 2.8 * sc * (1.0 + 0.2 * gen);
  var yb = 0.0; var wb = 0.0; var yw = 0.0; var ww = 0.0;
  let r2 = i32(ceil(s2 * 2.5));
  for (var k = -r2; k <= r2; k++) {
    let xk = x + f32(k);
    var t = rowLoad(xk, yi).x;
    if (comp > 0.0) {
      let a = compSignal(rowLoad(xk - P * 0.25, yi), xk - P * 0.25, wsc, ph);
      let b = compSignal(rowLoad(xk + P * 0.25, yi), xk + P * 0.25, wsc, ph);
      t = mix(t, 0.5 * (a + b), comp);
    }
    let w1 = exp(-f32(k * k) / (2.0 * s1 * s1));
    let w2 = exp(-f32(k * k) / (2.0 * s2 * s2));
    yb += t * w1; wb += w1;
    yw += t * w2; ww += w2;
  }
  yb /= wb; yw /= ww;
  var Y = yb + 0.9 * u.h.x * (1.0 + 0.3 * gen) * (yb - yw);

  // Estela de las luces hacia la derecha y eco (fantasma) por cinta gastada.
  var tail = 0.0; var tw = 0.0;
  for (var k = 1; k <= 8; k++) {
    let w = exp(-f32(k) / 3.0);
    tail += rowLoad(x - f32(k) * sc, yi).x * w;
    tw += w;
  }
  Y = mix(Y, max(Y, tail / tw), 0.15 + 0.35 * wear);
  Y += 0.10 * wear * (rowLoad(x - 7.0 * sc, yi).x - Y);

  // Color: muy poco ancho de banda (~40 muestras por línea) y desfasado a la derecha.
  // Con señal compuesta se demodula la subportadora: el detalle fino de la luminancia
  // se cuela como arcoíris.
  let sc3 = 5.5 * sc * bleed * (1.0 + 0.35 * gen);
  let delay = 2.5 * sc * bleed * (1.0 + 0.4 * gen);
  let rc = i32(ceil(sc3 * 2.5));
  var iq = vec2f(0.0); var iqc = vec2f(0.0); var wc = 0.0;
  for (var k = -rc; k <= rc; k++) {
    let w = exp(-f32(k * k) / (2.0 * sc3 * sc3));
    let xk = x - delay + f32(k);
    let yiq = rowLoad(xk, yi);
    iq += yiq.yz * w;
    if (comp > 0.0) {
      let s = compSignal(yiq, xk, wsc, ph);
      iqc += 2.0 * s * vec2f(cos(wsc * xk + ph), sin(wsc * xk + ph)) * w;
    }
    wc += w;
  }
  iq = mix(iq, iqc, comp) / wc * (0.85 - 0.06 * gen);

  // Cinta gastada: zonas donde el color se pierde y el tono se corre.
  let loss = smoothstep(0.55, 0.9, valueNoise(vec2f(0.3, yf * 0.03), seed + 23u) * 0.5 + 0.5) * wear;
  iq *= 1.0 - loss * 0.8;
  let hue = valueNoise(vec2f(0.7, yf * 0.05), seed + 25u) * 0.25 * wear;
  if (u.d.x > 20.5) { iq *= 0.8; }
  iq = vec2f(iq.x * cos(hue) - iq.y * sin(hue), iq.x * sin(hue) + iq.y * cos(hue));

  // Ruido de cinta: en franjas horizontales, más marcado en el color y en cada copia.
  let nAmt = noise * (1.0 + 0.5 * gen);
  Y += (valueNoise(vec2f(pos.x / (3.0 * sc), yf), seed + 7u) * 0.7 + hashGauss(vec2i(pos.xy), seed + 9u) * 0.4) * 0.022 * nAmt;
  iq += vec2f(valueNoise(vec2f(pos.x / (40.0 * sc), yf * 0.5), seed + 11u),
              valueNoise(vec2f(pos.x / (40.0 * sc), yf * 0.5), seed + 13u)) * 0.022 * nAmt * select(1.0, 0.25, u.d.x > 20.5);
  Y += band * hashGauss(vec2i(pos.xy), seed + 15u) * 0.25;
  Y += hs * hashGauss(vec2i(pos.xy), seed + 19u) * 0.15;

  // Pérdidas de señal: trazos blancos cortos, muchos más en una cinta gastada.
  if (hash01(vec2i(1, yi), seed + 17u) < 0.006 * noise + 0.05 * wear) {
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
  // Cada copia levanta los negros y baja el contraste.
  let lift = 0.03 + 0.02 * gen;
  rgb = clamp(rgb * (0.94 - 0.03 * gen) + vec3f(lift), vec3f(0.0), vec3f(1.0));
  return vec4f(rgb, 1.0);
}
