// Versión WebGL2 de final.wgsl.
uniform sampler2D src;
uniform sampler2D aux0;
uniform sampler2D aux1;
uniform sampler2D aux2;

const uint FX_PLATA = 1u;
const uint FX_INSTANT = 2u;
const uint FX_VHS = 3u;
const uint FX_DESECHABLE = 4u;
const uint FX_CCD = 5u;

vec3 srcAt(vec2 p) {
  vec2 pc = clamp(p, vec2(0.5), u.c.xy - 0.5);
  vec2 q = pc - u.b.xy - 0.5;
  ivec2 dims = textureSize(src, 0);
  ivec2 i0 = ivec2(floor(q));
  vec2 f = q - floor(q);
  vec3 a = texelFetch(src, clamp(i0, ivec2(0), dims - 1), 0).rgb;
  vec3 b = texelFetch(src, clamp(i0 + ivec2(1, 0), ivec2(0), dims - 1), 0).rgb;
  vec3 c = texelFetch(src, clamp(i0 + ivec2(0, 1), ivec2(0), dims - 1), 0).rgb;
  vec3 d = texelFetch(src, clamp(i0 + ivec2(1, 1), ivec2(0), dims - 1), 0).rgb;
  return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

struct Emul {
  vec3 k; vec3 shift; vec3 lift; vec3 top;
  float sat; float grainCell; float grainAmt; float mono;
  vec3 halTint; float halGain;
  vec3 shadowTint; vec3 highTint; float vig;
};

Emul emulsion(uint fx) {
  Emul e;
  e.k = vec3(0.92, 0.90, 0.88); e.shift = vec3(0.05, 0.0, -0.05);
  e.lift = vec3(0.0055, 0.0065, 0.0085); e.top = vec3(0.975, 0.97, 0.96);
  e.sat = 0.92; e.grainCell = 0.00042; e.grainAmt = 1.0; e.mono = 0.0;
  e.halTint = vec3(1.0, 0.30, 0.07); e.halGain = 1.6;
  e.shadowTint = vec3(1.0); e.highTint = vec3(1.0); e.vig = 1.0;
  if (fx == FX_PLATA) {
    e.k = vec3(1.06); e.shift = vec3(0.0);
    e.lift = vec3(0.012); e.top = vec3(0.965);
    e.sat = 0.0; e.grainCell = 0.00055; e.grainAmt = 1.3; e.mono = 1.0;
    e.halTint = vec3(0.9); e.halGain = 0.6;
  } else if (fx == FX_INSTANT) {
    e.k = vec3(0.80, 0.79, 0.74); e.shift = vec3(0.06, 0.02, -0.03);
    e.lift = vec3(0.032, 0.042, 0.050); e.top = vec3(0.93, 0.915, 0.86);
    e.sat = 0.80; e.grainCell = 0.0003; e.grainAmt = 0.55;
    e.halTint = vec3(1.0, 0.55, 0.3); e.halGain = 0.8;
    e.shadowTint = vec3(0.90, 1.0, 1.05); e.highTint = vec3(1.04, 1.0, 0.92); e.vig = 0.8;
  } else if (fx == FX_DESECHABLE) {
    e.k = vec3(0.98, 0.97, 0.92); e.shift = vec3(0.03, 0.05, -0.04);
    e.lift = vec3(0.010, 0.015, 0.012); e.top = vec3(0.97, 0.965, 0.935);
    e.sat = 1.08; e.grainCell = 0.0006; e.grainAmt = 1.35;
    e.halTint = vec3(1.0, 0.32, 0.08); e.halGain = 1.4;
    e.shadowTint = vec3(0.95, 1.03, 0.98); e.highTint = vec3(1.03, 1.0, 0.95); e.vig = 1.2;
  }
  return e;
}

vec3 filmCurve(vec3 x, Emul e) {
  vec3 stops = log2(max(x, vec3(1e-6)) / 0.18);
  vec3 x0 = 1.5163 / e.k;
  vec3 l = 1.0 / (1.0 + exp(-e.k * (stops + e.shift - x0)));
  return e.lift + (e.top - e.lift) * l;
}

float grainOctave(vec2 pf, float cell, uint seed) {
  float px = u.c.z;
  float c = max(cell, px);
  float a = min(1.0, cell / px);
  return a * valueNoise(pf / c - 0.5, seed);
}

float grainField(vec2 pf, float cell, uint seed) {
  return 1.25 * grainOctave(pf, cell, seed) + 0.55 * grainOctave(pf, cell * 0.5, seed ^ 0x51ed27u);
}

vec3 filmPath(uint fx, vec2 srcP, vec2 uvImg, vec2 uvSrc, vec2 pf, vec2 imgLocal) {
  Emul e = emulsion(fx);
  uint seed = uint(u.c.w);
  float exposure = u.d.w;
  vec4 rect = u.imgRect;

  vec2 aspect = rect.zw / max(rect.z, rect.w);
  vec2 dv = (uvImg - 0.5) * aspect;
  float r = length(dv) / length(aspect * 0.5);

  vec3 orig = srcAt(srcP);
  if (u.h.z > 0.0) {
    vec2 dir = normalize(dv + vec2(1e-6));
    float off = 0.0014 * u.h.z * r * r / u.c.z;
    orig = vec3(srcAt(srcP + dir * off).r, orig.g, srcAt(srcP - dir * off).b);
  }

  float hl = smoothstep(0.55, 1.0, luma(orig));
  vec3 c = orig * (1.0 + 3.0 * hl * hl) * exposure;
  float t = u.e.x;
  vec3 wb = vec3(1.0 + 0.12 * t, 1.0, 1.0 - 0.12 * t);
  c *= wb / luma(wb);

  if (u.f.z > 0.0) {
    vec3 soft = textureLod(aux2, uvSrc, 0.0).rgb * wb / luma(wb);
    float w = u.f.z * 0.55;
    if (fx == FX_DESECHABLE) w = u.f.z * 0.9 * smoothstep(0.25, 1.0, r);
    c = mix(c, soft, clamp(w, 0.0, 1.0));
  }

  if (fx == FX_DESECHABLE && u.g.x > 0.0) {
    c *= mix(1.0, 1.3 * exp(-r * r * 1.7) + 0.18, u.g.x);
  }

  float tv = u.f.y * 1.1 * r * e.vig;
  c *= 1.0 / ((1.0 + tv * tv) * (1.0 + tv * tv));

  float hal = textureLod(aux0, uvSrc, 0.0).r;
  c += e.halTint * hal * u.e.w * e.halGain;
  c += textureLod(aux1, uvSrc, 0.0).rgb * u.f.x * 0.25;

  if (e.mono > 0.5) c = vec3(dot(c, vec3(0.30, 0.59, 0.11)));

  vec3 film = filmCurve(c, e);
  float lf = luma(film);
  film = max(mix(vec3(lf), film, e.sat), vec3(0.0));
  film *= mix(e.shadowTint, e.highTint, smoothstep(0.02, 0.5, lf));

  if (fx == FX_PLATA && u.f.w > 0.0) {
    vec3 tint = mix(vec3(0.62, 0.42, 0.25), vec3(1.0, 0.94, 0.82), smoothstep(0.0, 0.7, lf));
    film = mix(film, vec3(lf) * tint * 1.08, u.f.w);
  }
  if (fx == FX_INSTANT) {
    float edge = min(min(uvImg.x, 1.0 - uvImg.x), min(uvImg.y, 1.0 - uvImg.y));
    float n = valueNoise(uvImg * 5.0, seed + 29u) * 0.5 + 0.5;
    float band = 1.0 - smoothstep(0.0, 0.05 + 0.06 * n, edge);
    film = mix(film, film * vec3(1.05, 1.02, 0.86) + vec3(0.05, 0.04, 0.0), band * u.h.w * 0.8);
    float blot = smoothstep(0.6, 0.95, valueNoise(uvImg * 2.5, seed + 31u) * 0.5 + 0.5) * u.h.w;
    film += vec3(0.035, 0.028, 0.0) * blot;
    film = mix(film, film * vec3(1.0, 0.93, 0.76) * 0.9 + vec3(0.05, 0.04, 0.02), u.f.w);
  }
  if (fx == FX_DESECHABLE && u.date.w > 0.5) {
    float ch = min(rect.z, rect.w) * 0.045;
    vec2 origin = vec2(rect.z * 0.93 - DATE_WIDTH * ch, rect.w * 0.92 - ch);
    float d = dateDist((imgLocal - origin) / ch, uint(u.date.x) % 100u, uint(u.date.y), uint(u.date.z), 0.12, false);
    float px = 1.0 / ch;
    float core = 1.0 - smoothstep(0.07 - px, 0.07 + px, d);
    float glow = exp(-d * d / 0.02);
    film = mix(film, vec3(1.0, 0.27, 0.045), core * 0.85);
    film += vec3(1.0, 0.25, 0.03) * glow * 0.3;
  }

  vec3 v = linearToSrgb(film);
  float vl = luma(v);
  float bell = 0.3 + 2.8 * vl * (1.0 - vl);
  float cell = e.grainCell * u.e.z;
  float nL = grainField(pf, cell, seed);
  vec3 n;
  if (e.mono < 0.5) {
    float nR = grainField(pf, cell * 0.9, seed + 11u);
    float nG = grainField(pf, cell, seed + 23u);
    float nB = grainField(pf, cell * 1.35, seed + 37u);
    n = vec3(nL) * 0.75 + vec3(nR, nG, nB) * 0.4;
  } else {
    n = vec3(nL * 1.1);
  }
  v += n * (0.028 * u.e.y * e.grainAmt * bell);
  return clamp(v, vec3(0.0), vec3(1.0));
}

vec3 vhsPath(vec2 uvImg, vec2 gpx) {
  vec3 v = textureLod(aux0, uvImg, 0.0).rgb;
  float lines = float(textureSize(aux0, 0).y);
  float scale = u.imgRect.w / lines;
  float scan = clamp((scale - 1.5) / 2.0, 0.0, 1.0);
  float w = 0.5 + 0.5 * cos(6.2831853 * uvImg.y * lines);
  v *= 1.0 - 0.08 * w * scan;
  v += hashGauss(ivec2(gpx), uint(u.c.w) + 101u) * 0.008 * u.g.w;
  return clamp(v, vec3(0.0), vec3(1.0));
}

vec3 ccdPath(vec2 uvImg) {
  vec3 v = textureLod(aux0, uvImg, 0.0).rgb;
  vec2 aspect = u.imgRect.zw / max(u.imgRect.z, u.imgRect.w);
  float r = length((uvImg - 0.5) * aspect) / length(aspect * 0.5);
  float tv = (0.25 + 0.5 * u.f.y) * r;
  v *= 1.0 / (1.0 + tv * tv);
  return v;
}

vec3 frameColor(vec2 gpx) {
  vec2 outDims = u.a.zw;
  vec2 pfo = gpx / max(outDims.x, outDims.y);
  uint seed = uint(u.c.w);
  vec3 paper = vec3(0.925, 0.92, 0.895);
  paper += valueNoise(pfo / 0.004, seed + 41u) * 0.010 + valueNoise(pfo / 0.0009, seed + 43u) * 0.006;
  vec4 r = u.imgRect;
  vec2 dd = max(max(r.xy - gpx, gpx - (r.xy + r.zw)), vec2(0.0));
  float dist = length(dd);
  paper *= 1.0 - 0.10 * exp(-dist / (0.006 * outDims.x));
  paper *= mix(vec3(1.0), vec3(1.0, 0.95, 0.82), u.f.w * 0.7);
  return clamp(paper, vec3(0.0), vec3(1.0));
}

vec4 finalPass(vec4 pos) {
  vec2 gpx = u.a.xy + pos.xy;
  uint fx = uint(u.d.x + 0.5);
  uint seed = uint(u.c.w);
  vec4 rect = u.imgRect;
  vec3 outc;
  bool inImg = all(greaterThanEqual(gpx, rect.xy)) && all(lessThan(gpx, rect.xy + rect.zw));
  if (!inImg) {
    outc = frameColor(gpx);
  } else {
    vec2 imgLocal = gpx - rect.xy;
    vec2 srcP = imgLocal + u.b.zw;
    vec2 uvImg = imgLocal / rect.zw;
    vec2 uvSrc = srcP / u.c.xy;
    vec2 pf = imgLocal * u.c.z;
    vec3 res;
    if (fx == FX_VHS) res = vhsPath(uvImg, gpx);
    else if (fx == FX_CCD) res = ccdPath(uvImg);
    else res = filmPath(fx, srcP, uvImg, uvSrc, pf, imgLocal);
    vec3 o = linearToSrgb(srcAt(srcP));
    outc = mix(o, res, u.d.y);
    if (gpx.x < u.d.z * u.a.z) outc = o;
  }
  if (u.d.z > 0.0 && abs(gpx.x - u.d.z * u.a.z) < 1.0) outc = vec3(0.92);
  float dz = (hash01(ivec2(gpx), seed ^ 0xabcdefu) - hash01(ivec2(gpx), seed ^ 0x123457u)) / 255.0;
  return vec4(clamp(outc + dz, vec3(0.0), vec3(1.0)), 1.0);
}
