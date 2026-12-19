// Versión WebGL2 de vhs.wgsl. u.a.zw es el tamaño del cuadro de video.
uniform sampler2D src;

vec4 vhsPrep(vec4 pos) {
  vec2 dims = u.a.zw;
  vec2 uv = pos.xy / dims;
  vec3 v = linearToSrgb(textureLod(src, uv, 0.0).rgb * u.d.w);
  if (u.date.w > 0.5) {
    float ch = dims.y * 0.052;
    float px = 1.0 / ch;
    vec2 pPlay = (pos.xy - vec2(dims.x * 0.07, dims.y * 0.075)) / ch;
    uint play[4] = uint[4](0x73u, 0x38u, 0x77u, 0x6Eu);
    float d = 1e5;
    for (uint i = 0u; i < 4u; i++) {
      d = min(d, glyphDist(pPlay - vec2(float(i) * 0.82, 0.0), play[i], 0.0, true));
    }
    vec2 tp = pPlay - vec2(4.0 * 0.82 + 0.35, 0.0);
    float tri = max(-tp.x, abs(tp.y - 0.5) - 0.5 * (1.0 - tp.x / 0.75)) * 0.8;
    d = min(d, max(tri, 0.0));
    vec2 pDate = (pos.xy - vec2(dims.x * 0.07, dims.y * 0.86)) / ch;
    d = min(d, dateDist(pDate, uint(u.date.z), uint(u.date.y), uint(u.date.x) % 100u, 0.0, true));
    float core = 1.0 - smoothstep(0.06 - px, 0.06 + px, d);
    float shade = 1.0 - smoothstep(0.09, 0.2, d);
    v = mix(v, vec3(0.04), shade * 0.55);
    v = mix(v, vec3(0.97), core);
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

vec4 vhsLine(vec4 pos) {
  vec2 dims = u.a.zw;
  uint seed = uint(u.c.w);
  float noiseAmt = u.g.w;
  float bleed = max(u.g.y, 0.05);
  float sc = dims.x / 640.0;
  int yi = int(pos.y);
  float yf = float(yi);

  float off = (hashGauss(ivec2(0, yi), seed) * 0.3 + valueNoise(vec2(0.5, yf * 0.07), seed + 3u) * 0.9) * noiseAmt * sc;
  float bandY = dims.y * (0.80 + 0.08 * hash01(ivec2(7, 7), seed));
  float band = exp(-pow((yf - bandY) / (dims.y * 0.018), 2.0)) * u.g.z;
  off += band * (5.0 + 12.0 * hash01(ivec2(3, yi), seed)) * sc;
  float hs = smoothstep(dims.y * 0.975, dims.y, yf);
  off += hs * 12.0 * sc;
  float x = pos.x - off;

  float s1 = 0.9 * sc;
  float s2 = 2.8 * sc;
  float yb = 0.0, wb = 0.0, yw = 0.0, ww = 0.0;
  int r2 = int(ceil(s2 * 2.5));
  for (int k = -r2; k <= r2; k++) {
    float t = rowLoad(x + float(k), yi).x;
    float w1 = exp(-float(k * k) / (2.0 * s1 * s1));
    float w2 = exp(-float(k * k) / (2.0 * s2 * s2));
    yb += t * w1; wb += w1;
    yw += t * w2; ww += w2;
  }
  yb /= wb; yw /= ww;
  float Y = yb + 0.9 * u.h.x * (yb - yw);

  float sc3 = 5.5 * sc * bleed;
  float delay = 2.5 * sc * bleed;
  int rc = int(ceil(sc3 * 2.5));
  vec2 iq = vec2(0.0);
  float wc = 0.0;
  for (int k = -rc; k <= rc; k++) {
    float w = exp(-float(k * k) / (2.0 * sc3 * sc3));
    iq += rowLoad(x - delay + float(k), yi).yz * w;
    wc += w;
  }
  iq = iq / wc * 0.85;

  Y += (valueNoise(vec2(pos.x / (3.0 * sc), yf), seed + 7u) * 0.7 + hashGauss(ivec2(pos.xy), seed + 9u) * 0.4) * 0.022 * noiseAmt;
  iq += vec2(valueNoise(vec2(pos.x / (40.0 * sc), yf * 0.5), seed + 11u),
             valueNoise(vec2(pos.x / (40.0 * sc), yf * 0.5), seed + 13u)) * 0.022 * noiseAmt;
  Y += band * hashGauss(ivec2(pos.xy), seed + 15u) * 0.25;
  Y += hs * hashGauss(ivec2(pos.xy), seed + 19u) * 0.15;

  if (hash01(ivec2(1, yi), seed + 17u) < 0.01 * noiseAmt) {
    float start = hash01(ivec2(2, yi), seed + 17u) * dims.x;
    float len = (15.0 + 60.0 * hash01(ivec2(4, yi), seed + 17u)) * sc;
    float t = (pos.x - start) / len;
    if (t > 0.0 && t < 1.0) Y = mix(Y, 0.95, 0.85 * sin(t * 3.14159));
  }

  vec3 rgb = vec3(Y + 0.956 * iq.x + 0.621 * iq.y,
                  Y - 0.272 * iq.x - 0.647 * iq.y,
                  Y - 1.106 * iq.x + 1.703 * iq.y);
  rgb = clamp(rgb * 0.94 + vec3(0.03), vec3(0.0), vec3(1.0));
  return vec4(rgb, 1.0);
}
