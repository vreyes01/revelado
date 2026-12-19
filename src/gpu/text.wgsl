// Texto de siete segmentos dibujado con funciones de distancia (sin texturas de fuente).
// Sirve para la fecha impresa de las cámaras y el texto en pantalla del VHS.
// Coordenadas del carácter: x en [0, 0.5], y en [0, 1] hacia abajo.

fn segDist(p: vec2f, a: vec2f, b: vec2f, square: bool) -> f32 {
  if (square) {
    let mn = min(a, b) - vec2f(0.055);
    let mx = max(a, b) + vec2f(0.055);
    let q = max(mn - p, p - mx);
    return max(q.x, q.y) + 0.055;
  }
  let pa = p - a;
  let ba = b - a;
  let h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
  return length(pa - ba * h);
}

// Máscara de segmentos: a=1, b=2, c=4, d=8, e=16, f=32, g=64.
fn glyphDist(pIn: vec2f, mask: u32, italic: f32, square: bool) -> f32 {
  var p = pIn;
  p.x -= (1.0 - p.y) * italic;
  var d = 1e5;
  if ((mask & 1u) != 0u) { d = min(d, segDist(p, vec2f(0.06, 0.0), vec2f(0.44, 0.0), square)); }
  if ((mask & 2u) != 0u) { d = min(d, segDist(p, vec2f(0.5, 0.06), vec2f(0.5, 0.44), square)); }
  if ((mask & 4u) != 0u) { d = min(d, segDist(p, vec2f(0.5, 0.56), vec2f(0.5, 0.94), square)); }
  if ((mask & 8u) != 0u) { d = min(d, segDist(p, vec2f(0.06, 1.0), vec2f(0.44, 1.0), square)); }
  if ((mask & 16u) != 0u) { d = min(d, segDist(p, vec2f(0.0, 0.56), vec2f(0.0, 0.94), square)); }
  if ((mask & 32u) != 0u) { d = min(d, segDist(p, vec2f(0.0, 0.06), vec2f(0.0, 0.44), square)); }
  if ((mask & 64u) != 0u) { d = min(d, segDist(p, vec2f(0.06, 0.5), vec2f(0.44, 0.5), square)); }
  return d;
}

fn digitMask(n: u32) -> u32 {
  var m = array<u32, 10>(0x3Fu, 0x06u, 0x5Bu, 0x4Fu, 0x66u, 0x6Du, 0x7Du, 0x07u, 0x7Fu, 0x6Fu);
  return m[min(n, 9u)];
}

// Distancia a un texto de dígitos agrupados en pares: "AA MM DD" (6 dígitos, 3 grupos).
// p en unidades de altura de carácter, origen arriba a la izquierda del texto.
fn dateDist(p: vec2f, yy: u32, mm: u32, dd: u32, italic: f32, square: bool) -> f32 {
  var digits = array<u32, 6>(yy / 10u % 10u, yy % 10u, mm / 10u, mm % 10u, dd / 10u, dd % 10u);
  var d = 1e5;
  for (var i = 0u; i < 6u; i++) {
    let x0 = f32(i) * 0.78 + f32(i / 2u) * 0.45;
    d = min(d, glyphDist(p - vec2f(x0, 0.0), digitMask(digits[i]), italic, square));
  }
  return d;
}

// Ancho total de dateDist en unidades de altura.
const DATE_WIDTH: f32 = 5.0 * 0.78 + 2.0 * 0.45 + 0.5;
