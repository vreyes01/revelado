// Versión WebGL2 de vhs.wgsl. u.a.zw es el tamaño del cuadro de video.
uniform sampler2D src;

float colonDist(vec2 p) {
  vec2 a = abs(p - vec2(0.0, 0.3)) - vec2(0.055);
  vec2 b = abs(p - vec2(0.0, 0.7)) - vec2(0.055);
  return min(max(a.x, a.y), max(b.x, b.y)) + 0.055;
}

vec4 vhsPrep(vec4 pos) {
  vec2 dims = u.a.zw;
  vec2 uv = pos.xy / dims;
  vec2 uvSrc = (u.b.zw + uv * u.imgRect.zw) / u.c.xy;
  vec3 v = linearToSrgb(textureLod(src, uvSrc, 0.0).rgb * u.d.w);

  uint osd = uint(u.m.w + 0.5);
  uint seed = uint(u.c.w);
  if (u.d.x > 20.5) {
    // Cámara de video con visión nocturna: luz infrarroja propia, ganancia alta y todo verde.
    vec2 q = (uv - 0.5) * vec2(dims.x / dims.y, 1.0);
    float lum = 0.0;
    for (int i = 0; i < 9; i++) {
      vec2 o = vec2(float(i % 3 - 1), float(i / 3 - 1)) * 0.0022;
      lum += dot(textureLod(src, uvSrc + o, 0.0).rgb, vec3(0.62, 0.30, 0.08)) / 9.0;
    }
    float glow = 0.0;
    for (int i = 0; i < 12; i++) {
      float a = float(i) * 0.5236;
      vec3 g = textureLod(src, uvSrc + vec2(cos(a), sin(a)) * (i % 2 == 0 ? 0.012 : 0.028), 0.0).rgb;
      glow += smoothstep(0.35, 1.0, luma(g)) / 12.0;
    }
    float ir = mix(1.0, 0.12 + 1.5 * exp(-dot(q, q) * 4.2), u.g.x);
    float g = lum * u.d.w * 2.6 * ir + glow * 0.45;
    g = pow(g / (g + 0.42), 0.62) * 1.12;
    float cellN = hashGauss(ivec2(pos.xy / vec2(1.6, 1.0)), seed + 231u) * 0.6 + valueNoise(pos.xy / 2.6, seed + 233u) * 0.6;
    g += cellN * 0.075 * u.g.w * (1.15 - 0.6 * g);
    g *= 1.0 - 0.35 * smoothstep(0.35, 1.05, length(q));
    g = clamp(g, 0.0, 1.0);
    v = mix(vec3(0.02, 0.10, 0.045), vec3(0.62, 1.0, 0.66), g) * (0.12 + 0.88 * g);
  }
  if (osd > 0u) {
    float ch = dims.y * 0.052;
    float px = 1.0 / ch;
    float d = 1e5;
    float red = 1e5;
    vec2 pTop = (pos.xy - vec2(dims.x * 0.07, dims.y * 0.075)) / ch;
    if (osd == 1u) {
      uint play[4] = uint[4](0x73u, 0x38u, 0x77u, 0x6Eu);
      for (uint i = 0u; i < 4u; i++) {
        d = min(d, glyphDist(pTop - vec2(float(i) * 0.82, 0.0), play[i], 0.0, true));
      }
      vec2 tp = pTop - vec2(4.0 * 0.82 + 0.35, 0.0);
      float tri = max(-tp.x, abs(tp.y - 0.5) - 0.5 * (1.0 - tp.x / 0.75)) * 0.8;
      d = min(d, max(tri, 0.0));
    } else {
      red = length(pTop - vec2(0.3, 0.5)) - 0.32;
      uint rec[3] = uint[3](0x50u, 0x79u, 0x39u);
      for (uint i = 0u; i < 3u; i++) {
        d = min(d, glyphDist(pTop - vec2(0.95 + float(i) * 0.82, 0.0), rec[i], 0.0, true));
      }
      uint bseed = uint(u.t.y);
      uint hh = (bseed * 37u) % 12u + 1u;
      uint mm = ((bseed * 11u + 7u) + uint(u.t.x / 60.0)) % 60u;
      vec2 pT = (pos.xy - vec2(dims.x * 0.93 - 3.3 * ch, dims.y * 0.075)) / ch;
      d = min(d, glyphDist(pT, digitMask(hh / 10u), 0.0, true));
      d = min(d, glyphDist(pT - vec2(0.78, 0.0), digitMask(hh % 10u), 0.0, true));
      if (u.t.z < 0.5 || fract(u.t.x) < 0.5) d = min(d, colonDist(pT - vec2(1.42, 0.0)));
      d = min(d, glyphDist(pT - vec2(1.7, 0.0), digitMask(mm / 10u), 0.0, true));
      d = min(d, glyphDist(pT - vec2(2.48, 0.0), digitMask(mm % 10u), 0.0, true));
    }
    if (u.date.w > 0.5) {
      vec2 pDate = (pos.xy - vec2(dims.x * 0.07, dims.y * 0.86)) / ch;
      d = min(d, dateDist(pDate, uint(u.date.z), uint(u.date.y), uint(u.date.x) % 100u, 0.0, true));
    }
    float core = 1.0 - smoothstep(0.06 - px, 0.06 + px, d);
    float shade = 1.0 - smoothstep(0.09, 0.2, min(d, red));
    v = mix(v, vec3(0.04), shade * 0.55);
    v = mix(v, vec3(0.97), core);
    v = mix(v, vec3(0.92, 0.08, 0.06), 1.0 - smoothstep(-px, px, red));
  }
  float y = dot(v, vec3(0.299, 0.587, 0.114));
  float i2 = dot(v, vec3(0.596, -0.274, -0.322));
  float q = dot(v, vec3(0.211, -0.523, 0.312));
  return vec4(y, i2, q, 1.0);
}

vec3 rowLoad(float x, int y) {
  int w = textureSize(src, 0).x;
  float xf = clamp(x - 0.5, 0.0, float(w - 1));
  int x0 = int(floor(xf));
  int x1 = min(x0 + 1, w - 1);
  vec3 a = texelFetch(src, ivec2(x0, y), 0).rgb;
  vec3 b = texelFetch(src, ivec2(x1, y), 0).rgb;
  return mix(a, b, xf - float(x0));
}

float compSignal(vec3 yiq, float x, float w, float ph) {
  return yiq.x + yiq.y * cos(w * x + ph) + yiq.z * sin(w * x + ph);
}

vec4 vhsLine(vec4 pos) {
  vec2 dims = u.a.zw;
  uint seed = uint(u.c.w);
  float noiseAmt = u.g.w;
  float bleed = max(u.g.y, 0.05);
  float comp = u.m.x;
  float wear = u.m.y;
  float gen = max(u.m.z, 1.0) - 1.0;
  float sc = dims.x / 640.0;
  int yi = int(pos.y);
  float yf = float(yi);

  float off = (hashGauss(ivec2(0, yi), seed) * 0.3 + valueNoise(vec2(0.5, yf * 0.07), seed + 3u) * 0.9) * noiseAmt * sc * (1.0 + 0.4 * gen);
  float topBand = dims.y * 0.12;
  if (yf < topBand) {
    float t = 1.0 - yf / topBand;
    off += wear * (14.0 + 8.0 * valueNoise(vec2(yf * 0.2, 1.0), seed + 21u)) * sc * t * t;
  }
  float bandY = dims.y * fract(0.80 + 0.08 * hash01(ivec2(7, 7), uint(u.t.y)) - 0.06 * u.t.x);
  float band = exp(-pow((yf - bandY) / (dims.y * 0.018), 2.0)) * u.g.z;
  off += band * (5.0 + 12.0 * hash01(ivec2(3, yi), seed)) * sc;
  float hs = smoothstep(dims.y * 0.975, dims.y, yf) * (u.d.x > 10.5 ? 0.0 : 1.0);
  off += hs * 12.0 * sc;
  float x = pos.x - off;

  float P = 3.4 * sc;
  float wsc = 6.2831853 / P;
  float ph = (yi % 2) == 1 ? 3.14159265 : 0.0;

  float s1 = 0.9 * sc * (1.0 + 0.3 * gen);
  float s2 = 2.8 * sc * (1.0 + 0.2 * gen);
  float yb = 0.0, wb = 0.0, yw = 0.0, ww = 0.0;
  int r2 = int(ceil(s2 * 2.5));
  for (int k = -r2; k <= r2; k++) {
    float xk = x + float(k);
    float t = rowLoad(xk, yi).x;
    if (comp > 0.0) {
      float a = compSignal(rowLoad(xk - P * 0.25, yi), xk - P * 0.25, wsc, ph);
      float b = compSignal(rowLoad(xk + P * 0.25, yi), xk + P * 0.25, wsc, ph);
      t = mix(t, 0.5 * (a + b), comp);
    }
    float w1 = exp(-float(k * k) / (2.0 * s1 * s1));
    float w2 = exp(-float(k * k) / (2.0 * s2 * s2));
    yb += t * w1; wb += w1;
    yw += t * w2; ww += w2;
  }
  yb /= wb; yw /= ww;
  float Y = yb + 0.9 * u.h.x * (1.0 + 0.3 * gen) * (yb - yw);

  float tail = 0.0, tw = 0.0;
  for (int k = 1; k <= 8; k++) {
    float w = exp(-float(k) / 3.0);
    tail += rowLoad(x - float(k) * sc, yi).x * w;
    tw += w;
  }
  Y = mix(Y, max(Y, tail / tw), 0.15 + 0.35 * wear);
  Y += 0.10 * wear * (rowLoad(x - 7.0 * sc, yi).x - Y);

  float sc3 = 5.5 * sc * bleed * (1.0 + 0.35 * gen);
  float delay = 2.5 * sc * bleed * (1.0 + 0.4 * gen);
  int rc = int(ceil(sc3 * 2.5));
  vec2 iq = vec2(0.0), iqc = vec2(0.0);
  float wc = 0.0;
  for (int k = -rc; k <= rc; k++) {
    float w = exp(-float(k * k) / (2.0 * sc3 * sc3));
    float xk = x - delay + float(k);
    vec3 yiq = rowLoad(xk, yi);
    iq += yiq.yz * w;
    if (comp > 0.0) {
      float s = compSignal(yiq, xk, wsc, ph);
      iqc += 2.0 * s * vec2(cos(wsc * xk + ph), sin(wsc * xk + ph)) * w;
    }
    wc += w;
  }
  iq = mix(iq, iqc, comp) / wc * (0.85 - 0.06 * gen);

  float loss = smoothstep(0.55, 0.9, valueNoise(vec2(0.3, yf * 0.03), seed + 23u) * 0.5 + 0.5) * wear;
  iq *= 1.0 - loss * 0.8;
  float hue = valueNoise(vec2(0.7, yf * 0.05), seed + 25u) * 0.25 * wear;
  if (u.d.x > 20.5) iq *= 0.8;
  iq = vec2(iq.x * cos(hue) - iq.y * sin(hue), iq.x * sin(hue) + iq.y * cos(hue));

  float nAmt = noiseAmt * (1.0 + 0.5 * gen);
  Y += (valueNoise(vec2(pos.x / (3.0 * sc), yf), seed + 7u) * 0.7 + hashGauss(ivec2(pos.xy), seed + 9u) * 0.4) * 0.022 * nAmt;
  iq += vec2(valueNoise(vec2(pos.x / (40.0 * sc), yf * 0.5), seed + 11u),
             valueNoise(vec2(pos.x / (40.0 * sc), yf * 0.5), seed + 13u)) * 0.022 * nAmt * (u.d.x > 20.5 ? 0.25 : 1.0);
  Y += band * hashGauss(ivec2(pos.xy), seed + 15u) * 0.25;
  Y += hs * hashGauss(ivec2(pos.xy), seed + 19u) * 0.15;

  if (hash01(ivec2(1, yi), seed + 17u) < 0.006 * noiseAmt + 0.05 * wear) {
    float start = hash01(ivec2(2, yi), seed + 17u) * dims.x;
    float len = (15.0 + 60.0 * hash01(ivec2(4, yi), seed + 17u)) * sc;
    float t = (pos.x - start) / len;
    if (t > 0.0 && t < 1.0) Y = mix(Y, 0.95, 0.85 * sin(t * 3.14159));
  }

  vec3 rgb = vec3(Y + 0.956 * iq.x + 0.621 * iq.y,
                  Y - 0.272 * iq.x - 0.647 * iq.y,
                  Y - 1.106 * iq.x + 1.703 * iq.y);
  float lift = 0.03 + 0.02 * gen;
  rgb = clamp(rgb * (0.94 - 0.03 * gen) + vec3(lift), vec3(0.0), vec3(1.0));
  return vec4(rgb, 1.0);
}
