float segDist(vec2 p, vec2 a, vec2 b, bool square) {
  if (square) {
    vec2 mn = min(a, b) - vec2(0.055);
    vec2 mx = max(a, b) + vec2(0.055);
    vec2 q = max(mn - p, p - mx);
    return max(q.x, q.y) + 0.055;
  }
  vec2 pa = p - a;
  vec2 ba = b - a;
  float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
  return length(pa - ba * h);
}

float glyphDist(vec2 pIn, uint mask, float italic, bool square) {
  vec2 p = pIn;
  p.x -= (1.0 - p.y) * italic;
  float d = 1e5;
  if ((mask & 1u) != 0u) d = min(d, segDist(p, vec2(0.06, 0.0), vec2(0.44, 0.0), square));
  if ((mask & 2u) != 0u) d = min(d, segDist(p, vec2(0.5, 0.06), vec2(0.5, 0.44), square));
  if ((mask & 4u) != 0u) d = min(d, segDist(p, vec2(0.5, 0.56), vec2(0.5, 0.94), square));
  if ((mask & 8u) != 0u) d = min(d, segDist(p, vec2(0.06, 1.0), vec2(0.44, 1.0), square));
  if ((mask & 16u) != 0u) d = min(d, segDist(p, vec2(0.0, 0.56), vec2(0.0, 0.94), square));
  if ((mask & 32u) != 0u) d = min(d, segDist(p, vec2(0.0, 0.06), vec2(0.0, 0.44), square));
  if ((mask & 64u) != 0u) d = min(d, segDist(p, vec2(0.06, 0.5), vec2(0.44, 0.5), square));
  return d;
}

uint digitMask(uint n) {
  uint m[10] = uint[10](0x3Fu, 0x06u, 0x5Bu, 0x4Fu, 0x66u, 0x6Du, 0x7Du, 0x07u, 0x7Fu, 0x6Fu);
  return m[min(n, 9u)];
}

float dateDist(vec2 p, uint yy, uint mm, uint dd, float italic, bool square) {
  uint digits[6] = uint[6](yy / 10u % 10u, yy % 10u, mm / 10u, mm % 10u, dd / 10u, dd % 10u);
  float d = 1e5;
  for (uint i = 0u; i < 6u; i++) {
    float x0 = float(i) * 0.78 + float(i / 2u) * 0.45;
    d = min(d, glyphDist(p - vec2(x0, 0.0), digitMask(digits[i]), italic, square));
  }
  return d;
}

const float DATE_WIDTH = 5.0 * 0.78 + 2.0 * 0.45 + 0.5;
