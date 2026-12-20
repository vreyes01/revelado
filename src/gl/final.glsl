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
const uint FX_DIARIO = 6u;
const uint FX_CINE = 7u;
const uint FX_DIAPO = 8u;
const uint FX_CRUZADO = 9u;
const uint FX_LOMO = 10u;
const uint FX_CRT = 11u;
const uint FX_PRINT = 12u;
const uint FX_SUPER8 = 13u;
const uint FX_TINTYPE = 14u;
const uint FX_HALFTONE = 15u;
const uint FX_RISO = 16u;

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
  float dustDark;
};

Emul emulsion(uint fx) {
  Emul e;
  e.k = vec3(0.92, 0.90, 0.88); e.shift = vec3(0.05, 0.0, -0.05);
  e.lift = vec3(0.0055, 0.0065, 0.0085); e.top = vec3(0.975, 0.97, 0.96);
  e.sat = 0.92; e.grainCell = 0.00042; e.grainAmt = 1.0; e.mono = 0.0;
  e.halTint = vec3(1.0, 0.30, 0.07); e.halGain = 1.6;
  e.shadowTint = vec3(1.0); e.highTint = vec3(1.0); e.vig = 1.0; e.dustDark = 0.0;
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
  } else if (fx == FX_DIARIO) {
    e.k = vec3(0.98, 0.96, 0.92); e.shift = vec3(0.03, 0.05, -0.04);
    e.lift = vec3(0.008, 0.012, 0.010); e.top = vec3(0.975, 0.97, 0.945);
    e.sat = 1.1; e.grainCell = 0.00038; e.grainAmt = 0.9;
    e.halTint = vec3(1.0, 0.32, 0.08); e.halGain = 1.3;
    e.shadowTint = vec3(0.96, 1.03, 0.98); e.highTint = vec3(1.03, 1.0, 0.96);
  } else if (fx == FX_CINE) {
    e.k = vec3(0.90, 0.90, 0.92); e.shift = vec3(0.0, 0.02, 0.06);
    e.lift = vec3(0.007, 0.011, 0.015); e.top = vec3(0.97, 0.965, 0.955);
    e.sat = 0.95; e.grainCell = 0.0005; e.grainAmt = 1.1;
    e.halTint = vec3(1.0, 0.12, 0.03); e.halGain = 3.0;
    e.shadowTint = vec3(0.90, 1.02, 1.08); e.highTint = vec3(1.05, 1.0, 0.93);
  } else if (fx == FX_DIAPO) {
    e.k = vec3(1.30, 1.30, 1.28); e.shift = vec3(0.0, 0.0, 0.03);
    e.lift = vec3(0.0025, 0.0025, 0.003); e.top = vec3(0.985, 0.985, 0.98);
    e.sat = 1.15; e.grainCell = 0.0003; e.grainAmt = 0.6;
    e.halTint = vec3(1.0, 0.4, 0.12); e.halGain = 0.8; e.dustDark = 1.0;
  } else if (fx == FX_CRUZADO) {
    e.k = vec3(1.25, 1.15, 0.85); e.shift = vec3(0.10, 0.18, -0.35);
    e.lift = vec3(0.010, 0.012, 0.040); e.top = vec3(0.99, 0.99, 0.80);
    e.sat = 1.2; e.grainCell = 0.00045; e.grainAmt = 1.0;
    e.halTint = vec3(1.0, 0.5, 0.1); e.halGain = 1.2;
  } else if (fx == FX_SUPER8) {
    e.k = vec3(1.22, 1.20, 1.15); e.shift = vec3(0.02, 0.0, -0.02);
    e.lift = vec3(0.004, 0.004, 0.006); e.top = vec3(0.975, 0.965, 0.94);
    e.sat = 1.18; e.grainCell = 0.0011; e.grainAmt = 1.35;
    e.halTint = vec3(1.0, 0.35, 0.1); e.halGain = 1.3;
    e.shadowTint = vec3(0.97, 0.98, 1.05); e.highTint = vec3(1.05, 1.0, 0.9); e.vig = 1.3; e.dustDark = 1.0;
  } else if (fx == FX_PRINT) {
    e.k = vec3(0.86, 0.85, 0.82); e.shift = vec3(0.04, 0.0, -0.06);
    e.lift = vec3(0.030, 0.026, 0.022); e.top = vec3(0.94, 0.92, 0.85);
    e.sat = 0.86; e.grainCell = 0.00032; e.grainAmt = 0.7;
    e.halTint = vec3(1.0, 0.6, 0.35); e.halGain = 0.5;
    e.highTint = vec3(1.02, 1.0, 0.95); e.vig = 0.6;
  } else if (fx == FX_LOMO) {
    e.k = vec3(1.12, 1.10, 1.05); e.shift = vec3(0.02, 0.03, -0.06);
    e.lift = vec3(0.006, 0.008, 0.012); e.top = vec3(0.98, 0.97, 0.93);
    e.sat = 1.3; e.grainCell = 0.00055; e.grainAmt = 1.2;
    e.halTint = vec3(1.0, 0.3, 0.07); e.halGain = 1.2;
    e.shadowTint = vec3(0.92, 1.0, 1.08); e.highTint = vec3(1.05, 1.02, 0.90); e.vig = 1.8;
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


vec3 lightLeak(vec2 uvImg, uint seed) {
  vec3 total = vec3(0.0);
  for (uint i = 0u; i < 2u; i++) {
    uint hs = seed * 7u + i * 131u + 17u;
    if (i == 1u && hash01(ivec2(9, 9), hs) < 0.5) continue;
    uint side = uint(hash01(ivec2(1, 1), hs) * 4.0) % 4u;
    float t0 = 0.15 + 0.7 * hash01(ivec2(2, 2), hs);
    float d = uvImg.x;
    float along = uvImg.y;
    if (side == 1u) d = 1.0 - uvImg.x;
    if (side == 2u) { d = uvImg.y; along = uvImg.x; }
    if (side == 3u) { d = 1.0 - uvImg.y; along = uvImg.x; }
    float reach = 0.06 + 0.12 * hash01(ivec2(3, 3), hs);
    float width = 0.12 + 0.2 * hash01(ivec2(4, 4), hs);
    float n = valueNoise(vec2(along * 4.0, d * 3.0) + float(i) * 7.3, hs + 5u) * 0.5 + 0.5;
    float shape = exp(-d / (reach * (0.6 + 0.8 * n))) * exp(-pow((along - t0) / width, 2.0));
    vec3 col = mix(vec3(1.0, 0.18, 0.04), vec3(1.0, 0.62, 0.22), exp(-d * 10.0) * 0.8 + 0.2 * n);
    total += col * shape * (i == 0u ? 1.0 : 0.6);
  }
  return total;
}

float dustCover(vec2 pf, uint seed, float amount) {
  float px = u.c.z;
  float cov = 0.0;
  float C = 0.03;
  ivec2 cell = ivec2(floor(pf / C));
  for (int dy = -1; dy <= 1; dy++) {
    for (int dx = -1; dx <= 1; dx++) {
      ivec2 q = cell + ivec2(dx, dy);
      if (hash01(q, seed + 61u) < 0.35 * amount) {
        vec2 ctr = (vec2(q) + vec2(hash01(q, seed + 62u), hash01(q, seed + 63u))) * C;
        float rr = C * (0.015 + 0.07 * pow(hash01(q, seed + 64u), 3.0));
        float ang = hash01(q, seed + 65u) * 6.2831853;
        float el = 1.0 + 1.5 * hash01(q, seed + 66u);
        vec2 dv = pf - ctr;
        vec2 rot = vec2(dv.x * cos(ang) + dv.y * sin(ang), -dv.x * sin(ang) + dv.y * cos(ang));
        float dist = length(vec2(rot.x, rot.y * el));
        float edge = rr * (0.8 + 0.4 * valueNoise(dv / (rr * 0.6), seed + 67u));
        float w = max(px, rr * 0.15);
        cov = max(cov, (1.0 - smoothstep(edge - w, edge + w, dist)) * min(1.0, rr * 2.0 / px));
      }
    }
  }
  float C2 = 0.2;
  ivec2 cell2 = ivec2(floor(pf / C2));
  for (int dy = -1; dy <= 1; dy++) {
    for (int dx = -1; dx <= 1; dx++) {
      ivec2 q = cell2 + ivec2(dx, dy);
      if (hash01(q, seed + 71u) < 0.25 * amount) {
        vec2 ctr = (vec2(q) + vec2(hash01(q, seed + 72u), hash01(q, seed + 73u))) * C2;
        float R = C2 * (0.15 + 0.35 * hash01(q, seed + 74u));
        float a0 = hash01(q, seed + 75u) * 6.2831853;
        float span = 0.6 + 1.2 * hash01(q, seed + 76u);
        vec2 dv = pf - ctr;
        float da = fract((atan(dv.y, dv.x) - a0) / 6.2831853) * 6.2831853;
        if (da < span) {
          float thick = 0.00035 + 0.0004 * hash01(q, seed + 77u);
          float dist = abs(length(dv) - R);
          float w = max(px * 0.7, thick * 0.5);
          float ends = smoothstep(0.0, 0.15, da) * smoothstep(span, span - 0.15, da);
          cov = max(cov, (1.0 - smoothstep(thick, thick + w, dist)) * min(1.0, thick * 2.0 / px) * ends);
        }
      }
    }
  }
  for (int i = 0; i < 3; i++) {
    uint hs = seed + 81u + uint(i) * 13u;
    if (hash01(ivec2(i, 0), hs) < 0.45 * amount) {
      float x = hash01(ivec2(i, 1), hs) * u.imgRect.z * px + 0.002 * sin(pf.y * 9.0 + float(i));
      float thick = 0.00025 + 0.0003 * hash01(ivec2(i, 2), hs);
      float dist = abs(pf.x - x);
      float fade = smoothstep(0.2, 0.6, valueNoise(vec2(pf.y * 6.0, float(i)), hs) * 0.5 + 0.5);
      cov = max(cov, (1.0 - smoothstep(thick, thick + max(px * 0.7, thick * 0.5), dist)) * min(1.0, thick * 2.0 / px) * fade);
    }
  }
  return clamp(cov, 0.0, 1.0);
}

float super8Gate(vec2 imgLocal, uint seed) {
  float g = u.o.x;
  vec4 rect = u.imgRect;
  float mn = min(rect.z, rect.w);
  vec2 pl = imgLocal / mn;
  vec2 half_ = rect.zw / mn * 0.5;
  float px = 1.0 / mn;
  float rad = 0.05 + 0.06 * g;
  float inset = 0.004 + 0.02 * g;
  float wob = (valueNoise(pl * 7.0, seed + 83u) * 0.0025 + valueNoise(pl * 60.0, seed + 85u) * 0.0007) * g;
  vec2 q = abs(pl - half_) - (half_ - inset - rad);
  float sd = length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - rad + wob;
  float soft = 0.004 + 0.012 * g + px;
  float m = 1.0 - smoothstep(-soft, soft * 0.3, sd);

  float hx = pl.x;
  if ((seed & 1u) == 1u) hx = 2.0 * half_.x - pl.x;
  float y0 = half_.y * (0.4 + 0.8 * hash01(ivec2(5, 9), seed));
  float len = half_.y * 0.7;
  float ty = (pl.y - y0) / len;
  float ph = hash01(ivec2(9, 5), seed) * 6.2831853;
  float fx0 = inset + 0.01 + 0.012 * sin(5.0 * ty + ph) + 0.05 * ty * ty;
  float dfx = (0.06 * cos(5.0 * ty + ph) + 0.1 * ty) / len;
  float d = abs(hx - fx0) / sqrt(1.0 + dfx * dfx);
  float along = smoothstep(-0.05, 0.05, ty) * (1.0 - smoothstep(0.9, 1.0, ty));
  float w = 0.0007 + px * 0.5;
  float hair = (1.0 - smoothstep(w - px, w + px, d)) * along * smoothstep(0.15, 0.45, g);
  m *= 1.0 - 0.85 * hair;
  return m;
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
  if (fx == FX_SUPER8) c *= 1.0 + 0.07 * valueNoise(uvImg * 1.3, seed + 81u);

  if (u.f.z > 0.0) {
    vec3 soft = textureLod(aux2, uvSrc, 0.0).rgb * wb / luma(wb);
    float w = u.f.z * 0.55;
    if (fx == FX_DESECHABLE || fx == FX_LOMO) w = u.f.z * 0.9 * smoothstep(0.25, 1.0, r);
    if (fx == FX_SUPER8) w = u.f.z * (0.45 + 0.45 * smoothstep(0.3, 1.0, r));
    c = mix(c, soft, clamp(w, 0.0, 1.0));
  }

  if (fx == FX_DESECHABLE && u.g.x > 0.0) {
    c *= mix(1.0, 1.3 * exp(-r * r * 1.7) + 0.18, u.g.x);
  }

  float tv = u.f.y * 1.1 * r * e.vig;
  c *= 1.0 / ((1.0 + tv * tv) * (1.0 + tv * tv));

  if (u.k.x > 0.0) c += lightLeak(uvImg, seed) * u.k.x * 0.9;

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
  if (fx != FX_PLATA && fx != FX_INSTANT && u.f.w > 0.0) {
    vec3 aged = film * vec3(1.06, 0.90, 0.80) * 0.92 + vec3(0.045, 0.028, 0.012);
    film = mix(film, mix(vec3(luma(aged)), aged, 0.85), u.f.w);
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
  if (u.k.y > 0.0) {
    float dcov = dustCover(pf, seed, u.k.y);
    v = mix(v, e.dustDark > 0.5 ? vec3(0.06) : vec3(0.93), dcov * 0.9);
  }
  if (fx == FX_SUPER8 && u.o.x > 0.0) v *= super8Gate(imgLocal, seed);
  if (fx == FX_PRINT) {
    float fib = valueNoise(pf * vec2(900.0, 260.0), seed + 61u) * 0.6 + valueNoise(pf * 2400.0, seed + 63u) * 0.4;
    float sheen = valueNoise(uvImg * 3.0, seed + 67u);
    v *= 1.0 + fib * 0.022 + sheen * 0.015;
    v += (vec3(0.035, 0.03, 0.02) * u.f.w) * (1.0 - vl);
  }
  return clamp(v, vec3(0.0), vec3(1.0));
}

vec3 tintypePath(vec2 srcP, vec2 uvImg, vec2 uvSrc, vec2 pf, vec2 imgLocal) {
  uint seed = uint(u.c.w);
  vec4 rect = u.imgRect;
  vec2 aspect = rect.zw / max(rect.z, rect.w);
  vec2 dv = (uvImg - 0.5) * aspect;
  float r = length(dv) / length(aspect * 0.5);

  vec3 c = srcAt(srcP) * u.d.w;
  if (u.f.z > 0.0) {
    vec2 tp = normalize(vec2(-dv.y, dv.x) + vec2(1e-6));
    float lpx = 0.006 * max(rect.z, rect.w) * u.f.z * r * r;
    vec3 acc = vec3(0.0);
    for (int k = -2; k <= 2; k++) {
      acc += textureLod(aux2, uvSrc + tp * lpx * float(k) * 0.5 / u.c.xy, 0.0).rgb;
    }
    float w = clamp(u.f.z * (0.25 + 0.75 * smoothstep(0.2, 1.0, r)), 0.0, 1.0);
    c = mix(c, acc / 5.0, w);
  }
  float lum = dot(c, vec3(0.06, 0.20, 0.74));
  float tv = u.f.y * 1.2 * r;
  lum /= (1.0 + tv * tv) * (1.0 + tv * tv);

  float ch = u.h.w;
  float ang = hash01(ivec2(2, 8), seed) * 6.2831853;
  float ca = cos(ang); float sa = sin(ang);
  vec2 pa = uvImg * aspect;
  vec2 ru = vec2(ca * pa.x - sa * pa.y, sa * pa.x + ca * pa.y);
  float flow = valueNoise(ru * vec2(1.5, 18.0), seed + 101u) * 0.6 + valueNoise(pa * 4.0, seed + 103u) * 0.4;
  lum *= 1.0 + flow * 0.3 * ch;

  float stops = log2(max(lum, 1e-6) / 0.18);
  float d = 1.0 / (1.0 + exp(-1.45 * (stops - 0.15 - 1.5163 / 1.45)));
  vec3 shadow = vec3(0.012, 0.009, 0.007);
  vec3 mid = vec3(0.16, 0.14, 0.105);
  vec3 high = vec3(0.70, 0.66, 0.56);
  vec3 col = mix(mix(shadow, mid, smoothstep(0.0, 0.5, d)), high, smoothstep(0.45, 1.0, d));

  float mn = min(rect.z, rect.w);
  vec2 pl = imgLocal / mn;
  vec2 half_ = rect.zw / mn * 0.5;
  float g = u.o.x;
  float wob = (valueNoise(pl * 5.0, seed + 107u) * 0.012 + valueNoise(pl * 30.0, seed + 109u) * 0.005) * g;
  float rad = 0.03;
  vec2 q = abs(pl - half_) - (half_ - (0.008 + 0.03 * g) - rad);
  float sd = length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - rad + wob;
  float coat = 1.0 - smoothstep(-0.003 - 1.0 / mn, 0.003 + 1.0 / mn, sd);
  float rim = exp(-pow((sd + 0.008) / 0.004, 2.0)) * g;
  col = mix(shadow * 1.5, col + high * rim * 0.12 * (0.4 + ch), coat);

  float age = u.f.w;
  col *= mix(vec3(1.0), vec3(1.0, 0.9, 0.68), age * 0.8);
  float edge = min(min(pl.x, 2.0 * half_.x - pl.x), min(pl.y, 2.0 * half_.y - pl.y));
  float rn = valueNoise(pl * 14.0, seed + 111u) + valueNoise(pl * 60.0, seed + 113u) * 0.25;
  float rust = smoothstep(0.0, 0.25, rn + (1.0 - smoothstep(0.0, 0.1, edge)) * 1.2 - (2.4 - age)) * min(age * 2.0, 1.0);
  col = mix(col, vec3(0.20, 0.085, 0.03), rust * 0.8);

  vec3 v = linearToSrgb(col);
  v += vec3(grainField(pf, 0.00035, seed)) * 0.012;
  if (u.k.y > 0.0) {
    float dcov = dustCover(pf, seed, u.k.y);
    v = mix(v, vec3(0.04, 0.035, 0.03), dcov * 0.85);
  }
  return clamp(v, vec3(0.0), vec3(1.0));
}

float htScreen(vec2 p, float ang, float cellPx, float area) {
  float ca = cos(ang); float sa = sin(ang);
  vec2 q = vec2(ca * p.x + sa * p.y, -sa * p.x + ca * p.y) / cellPx;
  float s = 0.5 - 0.25 * (cos(6.2831853 * q.x) + cos(6.2831853 * q.y));
  float x = 1.0 - 2.0 * area;
  float t = 0.5 - 0.5 * sign(x) * pow(abs(x), 1.5625);
  float aa = 1.2 / cellPx;
  float ink = 1.0 - smoothstep(t - aa, t + aa, s);
  return max(ink * smoothstep(0.0, aa, area), smoothstep(1.0 - aa, 1.0, area));
}

vec4 htCmyk(vec3 v, float color) {
  vec3 ci = vec3(0.02, 0.33, 0.76);
  vec3 mi = vec3(0.76, 0.03, 0.23);
  vec3 yi = vec3(0.95, 0.79, 0.03);
  // Negro solo en los tonos oscuros (reemplaza parte de las tres tintas de color).
  float dark = 1.0 - pow(max(v.r, max(v.g, v.b)), 1.0 / 2.2);
  float k = smoothstep(0.5, 1.0, dark) * 0.9;
  vec3 t = clamp(v / (1.0 - k * 0.987), vec3(0.0), vec3(1.0));
  // Coberturas que, mezcladas como luz, dan el color pedido (las tintas reales no son puras).
  vec3 a = clamp(vec3(1.0) - t, vec3(0.0), vec3(1.0));
  for (int i = 0; i < 5; i++) {
    vec3 fc = vec3(1.0) - a.x * (vec3(1.0) - ci);
    vec3 fm = vec3(1.0) - a.y * (vec3(1.0) - mi);
    vec3 fy = vec3(1.0) - a.z * (vec3(1.0) - yi);
    vec3 r = fc * fm * fy;
    vec3 gr = vec3(r.r * (1.0 - ci.r) / max(fc.r, 1e-3), r.g * (1.0 - mi.g) / max(fm.g, 1e-3), r.b * (1.0 - yi.b) / max(fy.b, 1e-3));
    a = clamp(a + (r - t) / max(gr, vec3(1e-3)), vec3(0.0), vec3(1.0));
  }
  float mono = clamp((1.0 - dot(v, vec3(0.2126, 0.7152, 0.0722))) / 0.987, 0.0, 1.0);
  return vec4(a * color, mix(mono, k, color));
}

vec3 halftonePath(vec2 srcP, vec2 pf, vec2 imgLocal) {
  uint seed = uint(u.c.w);
  vec4 rect = u.imgRect;
  float cellPx = u.q.x * 0.004 * max(rect.z, rect.w);
  float fade = smoothstep(2.5, 5.0, cellPx);
  float shift = min(u.q.z * 0.6 * cellPx, 40.0);
  vec4 angles = vec4(0.2618, 1.3090, 0.0, 0.7854);
  vec3 inkLin[4] = vec3[4](vec3(0.02, 0.33, 0.76), vec3(0.76, 0.03, 0.23), vec3(0.95, 0.79, 0.03), vec3(0.013, 0.013, 0.016));
  float gain = u.q.w;

  vec3 paper = mix(vec3(0.92, 0.90, 0.84), vec3(0.86, 0.79, 0.62), u.f.w);
  paper += valueNoise(pf * vec2(900.0, 300.0), seed + 131u) * 0.01 + valueNoise(pf * 2600.0, seed + 133u) * 0.008;
  vec3 col = srgbToLinear(clamp(paper, vec3(0.0), vec3(1.0)));

  for (int i = 0; i < 4; i++) {
    if (i < 3 && u.q.y <= 0.0) continue;
    float a = hash01(ivec2(i, 17), seed) * 6.2831853;
    vec2 off = vec2(cos(a), sin(a)) * shift;
    vec3 v = clamp(srcAt(srcP - off) * u.d.w, vec3(0.0), vec3(1.0));
    vec4 cmyk = htCmyk(v, u.q.y);
    float area = cmyk[i];
    area = clamp(area + gain * 0.6 * area * (1.0 - area), 0.0, 1.0);
    float ink = mix(area, htScreen(imgLocal - off, angles[i], cellPx, area), fade);
    float dens = 0.88 + 0.12 * (valueNoise(pf * 300.0 + float(i) * 7.0, seed + 137u) * 0.5 + 0.5);
    col *= mix(vec3(1.0), inkLin[i], clamp(ink * dens, 0.0, 1.0));
  }
  return clamp(linearToSrgb(col), vec3(0.0), vec3(1.0));
}

// Risografía: tintas planas semitransparentes (en luz lineal) de cada combinación.
vec3 risoInk(uint pal, int i) {
  vec3 pink = vec3(1.0, 0.064, 0.26);
  vec3 blue = vec3(0.0, 0.19, 0.52);
  vec3 red = vec3(0.79, 0.027, 0.027);
  vec3 teal = vec3(0.0, 0.26, 0.26);
  vec3 yellow = vec3(1.0, 0.69, 0.0);
  vec3 black = vec3(0.02, 0.02, 0.025);
  if (pal == 1u) { return i == 0 ? red : teal; }
  if (pal == 2u) { return i == 0 ? yellow : blue; }
  if (pal == 3u) { return i == 0 ? pink : (i == 1 ? yellow : blue); }
  if (pal == 4u) { return i == 0 ? black : red; }
  return i == 0 ? pink : blue;
}

vec3 inv3(vec3 m0, vec3 m1, vec3 m2, vec3 b) {
  vec3 r0 = cross(m1, m2);
  vec3 r1 = cross(m2, m0);
  vec3 r2 = cross(m0, m1);
  float det = dot(m0, r0);
  return vec3(dot(r0, b), dot(r1, b), dot(r2, b)) / det;
}

// Cuánta tinta de cada color reproduce mejor el color pedido (tonos en escala perceptual).
vec3 risoSeparate(vec3 t, uint pal, int n) {
  vec3 gt = pow(t, vec3(1.0 / 2.2));
  vec3 a = vec3(0.3);
  for (int it = 0; it < 6; it++) {
    vec3 f0 = vec3(1.0) - a.x * (vec3(1.0) - risoInk(pal, 0));
    vec3 f1 = vec3(1.0) - a.y * (vec3(1.0) - risoInk(pal, 1));
    vec3 f2 = vec3(1.0);
    if (n > 2) { f2 = vec3(1.0) - a.z * (vec3(1.0) - risoInk(pal, 2)); }
    vec3 r = max(f0 * f1 * f2, vec3(1e-4));
    vec3 g = pow(r, vec3(1.0 / 2.2));
    vec3 dg = g / (2.2 * r);
    vec3 j0 = -r * (vec3(1.0) - risoInk(pal, 0)) / max(f0, vec3(1e-3)) * dg;
    vec3 j1 = -r * (vec3(1.0) - risoInk(pal, 1)) / max(f1, vec3(1e-3)) * dg;
    vec3 j2 = vec3(0.0);
    if (n > 2) { j2 = -r * (vec3(1.0) - risoInk(pal, 2)) / max(f2, vec3(1e-3)) * dg; }
    vec3 e = gt - g;
    float lam = 1e-3;
    vec3 m0 = vec3(dot(j0, j0) + lam, dot(j1, j0), dot(j2, j0));
    vec3 m1 = vec3(dot(j0, j1), dot(j1, j1) + lam, dot(j2, j1));
    vec3 m2 = vec3(dot(j0, j2), dot(j1, j2), dot(j2, j2) + lam);
    vec3 d = inv3(m0, m1, m2, vec3(dot(j0, e), dot(j1, e), dot(j2, e)));
    a = clamp(a + d, vec3(0.0), vec3(1.0));
  }
  return a;
}

vec3 risoPath(vec2 srcP, vec2 pf, vec2 imgLocal) {
  uint seed = uint(u.c.w);
  vec4 rect = u.imgRect;
  uint pal = uint(u.o.w + 0.5);
  int n = 2;
  if (pal == 3u) { n = 3; }
  float cellPx = u.q.x * 0.0018 * max(rect.z, rect.w);
  float fade = smoothstep(1.5, 3.0, cellPx);
  float shift = min(u.q.z * 0.004 * max(rect.z, rect.w), 40.0);
  float uneven = u.q.w;

  vec3 paper = vec3(0.95, 0.935, 0.89);
  paper += valueNoise(pf * vec2(900.0, 300.0), seed + 141u) * 0.01 + valueNoise(pf * 2600.0, seed + 143u) * 0.008;
  vec3 col = srgbToLinear(clamp(paper, vec3(0.0), vec3(1.0)));

  for (int i = 0; i < 3; i++) {
    if (i >= n) { break; }
    float ang = hash01(ivec2(i, 23), seed) * 6.2831853;
    vec2 off = vec2(cos(ang), sin(ang)) * shift * (i == 0 ? 0.0 : 1.0);
    vec3 t = clamp(srcAt(srcP - off) * u.d.w, vec3(0.0), vec3(1.0));
    vec3 a = risoSeparate(t, pal, n);
    float area = a[i];
    // Grano de tinta: umbral aleatorio con la misma distribución en toda la superficie.
    vec2 p = (imgLocal - off) / cellPx;
    float nz = (0.8 * valueNoise(p, seed + 151u + uint(i)) + 0.6 * valueNoise(p * 2.5, seed + 155u + uint(i))) / 0.79;
    float th = 0.5 * (1.0 + tanh(0.7978 * (nz + 0.0447 * nz * nz * nz)));
    float aa = clamp(0.8 / cellPx, 0.02, 0.3);
    float grainInk = max(smoothstep(th - aa, th + aa, area) * smoothstep(0.0, 0.03, area), smoothstep(0.97, 1.0, area));
    float ink = mix(area, grainInk, fade);
    // Tinta despareja: manchas suaves, bandas del rodillo y puntitos sin tinta.
    float blot = valueNoise(pf * 6.0 + vec2(float(i) * 5.0), seed + 161u) * 0.5 + 0.5;
    float band = valueNoise(vec2(float(i) * 3.0, pf.y * 9.0), seed + 163u) * 0.5 + 0.5;
    float voids = smoothstep(1.5, 1.9, valueNoise(pf * 1400.0 + vec2(float(i) * 11.0), seed + 167u));
    float dens = 1.0 - uneven * (0.15 * blot + 0.1 * smoothstep(0.6, 1.0, band) + 0.8 * voids);
    col *= mix(vec3(1.0), risoInk(pal, i), clamp(ink * dens, 0.0, 1.0));
  }
  return clamp(linearToSrgb(col), vec3(0.0), vec3(1.0));
}

vec3 plateFrame(vec2 gpx) {
  vec2 outDims = u.a.zw;
  vec2 pfo = gpx / max(outDims.x, outDims.y);
  uint seed = uint(u.c.w);
  vec3 col = vec3(0.12, 0.10, 0.085);
  col += vec3(0.035) * (1.0 - smoothstep(0.0, 0.9, length(pfo - vec2(0.2, 0.1))));
  col += valueNoise(pfo * vec2(6.0, 300.0), seed + 115u) * 0.012 + valueNoise(pfo * 900.0, seed + 117u) * 0.008;
  float edge = min(min(gpx.x, outDims.x - gpx.x), min(gpx.y, outDims.y - gpx.y)) / max(outDims.x, outDims.y);
  float age = u.f.w;
  float rn = valueNoise(pfo * 14.0, seed + 119u) + valueNoise(pfo * 60.0, seed + 121u) * 0.25;
  float rust = smoothstep(0.0, 0.25, rn + (1.0 - smoothstep(0.0, 0.03, edge)) * 1.5 - (2.2 - age)) * min(age * 2.0, 1.0);
  col = mix(col, vec3(0.42, 0.22, 0.10), rust * 0.85);
  return clamp(col, vec3(0.0), vec3(1.0));
}

vec3 beam(float dist, vec3 c) {
  vec3 sigma = mix(vec3(0.22), vec3(0.36), clamp(c, vec3(0.0), vec3(1.0)));
  return c * exp(-0.5 * dist * dist / (sigma * sigma)) / (sigma * 2.5066);
}

vec3 crtDisplay(vec2 uvImg, vec2 gpx) {
  vec4 rect = u.imgRect;
  float lines = float(textureSize(aux0, 0).y);
  float curv = u.n.y;
  vec2 d0 = uvImg * 2.0 - 1.0;
  vec2 d = d0 * (1.0 + curv * vec2(0.08, 0.11) * (d0.yx * d0.yx));
  vec2 uv = d * 0.5 + 0.5;

  vec2 pxUv = 1.5 / rect.zw;
  float rad = 0.02 + 0.05 * curv;
  vec2 q = abs(d) - (vec2(1.0) - rad);
  float sd = length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - rad;
  float inside = 1.0 - smoothstep(-pxUv.y * 2.0, pxUv.y * 2.0, sd);

  float ly = uv.y * lines - 0.5;
  float l0 = floor(ly);
  float f = ly - l0;
  vec3 c0 = srgbToLinear(textureLod(aux0, vec2(uv.x, (l0 + 0.5) / lines), 0.0).rgb);
  vec3 c1 = srgbToLinear(textureLod(aux0, vec2(uv.x, (l0 + 1.5) / lines), 0.0).rgb);
  vec3 plain = srgbToLinear(textureLod(aux0, uv, 0.0).rgb);
  vec3 scanned = beam(f, c0) + beam(1.0 - f, c1);
  float pxPerLine = rect.w / lines;
  vec3 c = mix(plain, scanned, clamp((pxPerLine - 1.5) / 2.0, 0.0, 1.0) * u.n.z);

  if (u.k.w > 0.0) {
    vec3 glow = vec3(0.0);
    for (int i = 0; i < 8; i++) {
      float a = float(i) * 0.7853982;
      vec2 o = vec2(cos(a), sin(a));
      glow += srgbToLinear(textureLod(aux0, uv + o * vec2(2.5 / lines * rect.w / rect.z, 2.5 / lines), 0.0).rgb);
      glow += srgbToLinear(textureLod(aux0, uv + o * vec2(7.0 / lines * rect.w / rect.z, 7.0 / lines), 0.0).rgb);
    }
    c += glow / 16.0 * 0.35 * u.k.w;
  }

  float triad = rect.z / 640.0;
  float t = (gpx.x - rect.x) / triad;
  vec3 w = vec3(0.35) + 1.3 * (0.5 + 0.5 * cos(6.2831853 * (vec3(t) - vec3(0.0, 1.0 / 3.0, 2.0 / 3.0))));
  float mfade = clamp((triad - 2.5) / 1.5, 0.0, 1.0) * u.n.w;
  c *= mix(vec3(1.0), w, mfade);

  if (u.t.z > 0.5) c *= 1.0 + 0.035 * exp(-pow((fract(uv.y + u.t.x * 0.25) - 0.5) / 0.12, 2.0));
  c = pow(max(c, vec3(0.0)), vec3(1.08));
  float r2 = dot(d0, d0) * 0.5;
  c *= 1.0 - 0.18 * r2;

  vec3 glass = vec3(0.012) + vec3(0.02) * (1.0 - smoothstep(0.0, 0.6, length(d0 - vec2(-0.4, -0.7))));
  return linearToSrgb(mix(glass, c, inside));
}

vec3 vhsPath(vec2 uvImg, vec2 gpx) {
  if (u.n.x > 0.5) {
    vec3 cv = crtDisplay(uvImg, gpx);
    cv += hashGauss(ivec2(gpx), uint(u.c.w) + 101u) * 0.008 * u.g.w;
    return clamp(cv, vec3(0.0), vec3(1.0));
  }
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


vec3 printPaper(vec2 gpx) {
  vec2 outDims = u.a.zw;
  vec2 pfo = gpx / max(outDims.x, outDims.y);
  uint seed = uint(u.c.w);
  float age = u.f.w;
  vec3 paper = vec3(0.95, 0.945, 0.925);
  paper += valueNoise(pfo * vec2(900.0, 260.0), seed + 61u) * 0.012 + valueNoise(pfo / 0.0009, seed + 43u) * 0.008;
  float edge = min(min(gpx.x, outDims.x - gpx.x), min(gpx.y, outDims.y - gpx.y)) / max(outDims.x, outDims.y);
  float blot = valueNoise(pfo * 6.0, seed + 71u) * 0.5 + 0.5;
  float yellow = clamp(age * (0.55 + 0.45 * blot) + age * (1.0 - smoothstep(0.0, 0.03, edge)) * 0.6, 0.0, 1.0);
  paper *= mix(vec3(1.0), vec3(0.98, 0.90, 0.72), yellow);
  float wornEdge = 1.0 - smoothstep(0.0, 0.0025 + 0.002 * (valueNoise(pfo * 80.0, seed + 73u) * 0.5 + 0.5), edge);
  paper *= 1.0 - 0.12 * wornEdge;
  vec4 r = u.imgRect;
  vec2 dd = max(max(r.xy - gpx, gpx - (r.xy + r.zw)), vec2(0.0));
  paper *= 1.0 - 0.05 * exp(-length(dd) / (0.002 * outDims.x));
  return clamp(paper, vec3(0.0), vec3(1.0));
}

vec3 super8Rebate(vec2 gpx) {
  vec4 r = u.imgRect;
  float s = max(r.z, r.w) / 5.79;
  bool landscape = r.z >= r.w;
  float along = gpx.y / s;
  float across = gpx.x / s;
  float imgStart = r.y / s;
  float imgLen = r.w / s;
  vec2 acrossImg = vec2(r.x, r.x + r.z) / s;
  if (!landscape) {
    along = gpx.x / s; across = gpx.y / s;
    imgStart = r.x / s; imgLen = r.z / s;
    acrossImg = vec2(r.y, r.y + r.w) / s;
  }
  uint seed = uint(u.c.w);
  float aa = 1.0 / s;
  vec3 col = vec3(0.022, 0.019, 0.017) + valueNoise(vec2(along, across) * 3.0, seed + 93u) * 0.006;
  float inAcross = smoothstep(acrossImg.x - aa, acrossImg.x + aa, across) * (1.0 - smoothstep(acrossImg.y - aa, acrossImg.y + aa, across));
  float beyond = max(1.0 - smoothstep(imgStart - 0.224 - aa, imgStart - 0.224 + aa, along),
                     smoothstep(imgStart + imgLen + 0.224 - aa, imgStart + imgLen + 0.224 + aa, along));
  col = mix(col, vec3(0.05, 0.038, 0.028), inAcross * beyond);
  float pa = min(abs(along - (imgStart - 0.112)), abs(along - (imgStart + imgLen + 0.112)));
  vec2 q = vec2(abs(across - 0.965), pa) - vec2(0.455 - 0.12, 0.57 - 0.12);
  float dh = length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - 0.12;
  col = mix(col, vec3(0.93, 0.90, 0.82), 1.0 - smoothstep(-aa, aa, dh));
  return col;
}

vec3 filmRebate(vec2 gpx) {
  vec4 r = u.imgRect;
  vec2 outDims = u.a.zw;
  float s = max(r.z, r.w) / 36.0;
  bool landscape = r.z >= r.w;
  float along = gpx.x / s;
  float across = gpx.y / s;
  float acrossTotal = outDims.y / s;
  float imgStart = r.x / s;
  float imgLen = r.z / s;
  if (!landscape) {
    along = gpx.y / s; across = gpx.x / s; acrossTotal = outDims.x / s;
    imgStart = r.y / s; imgLen = r.w / s;
  }
  uint seed = uint(u.c.w);
  float aa = 1.0 / s;
  vec3 col = vec3(0.035, 0.03, 0.028) + valueNoise(vec2(along, across) * 2.0, seed + 91u) * 0.006;
  float ac = min(across, acrossTotal - across);
  float pitch = 4.75;
  float ph = along - pitch * (floor(along / pitch) + 0.5);
  vec2 q = abs(vec2(ph, ac - 3.0)) - vec2(1.4 - 0.5, 0.99 - 0.5);
  float dh = length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - 0.5;
  col = mix(col, vec3(0.82, 0.80, 0.76), 1.0 - smoothstep(-aa, aa, dh));
  if (across > acrossTotal * 0.5) {
    float th = 1.1;
    vec2 tp = vec2(along, across - (acrossTotal - 1.65)) / th;
    uint n = 10u + seed % 25u;
    float x1 = (imgStart + 4.0) / th;
    float x2 = (imgStart + imgLen * 0.5 + 2.0) / th;
    float d = glyphDist(tp - vec2(x1, 0.0), digitMask(n / 10u), 0.0, true);
    d = min(d, glyphDist(tp - vec2(x1 + 0.75, 0.0), digitMask(n % 10u), 0.0, true));
    d = min(d, glyphDist(tp - vec2(x2, 0.0), digitMask(n / 10u), 0.0, true));
    d = min(d, glyphDist(tp - vec2(x2 + 0.75, 0.0), digitMask(n % 10u), 0.0, true));
    d = min(d, glyphDist(tp - vec2(x2 + 1.5, 0.0), 0x77u, 0.0, true));
    float pxU = aa / th;
    float txt = 1.0 - smoothstep(0.08 - pxU, 0.08 + pxU, d);
    col = mix(col, vec3(0.85, 0.55, 0.2), txt * 0.85);
  }
  return col;
}

vec4 finalPass(vec4 pos) {
  vec2 gpx = u.a.xy + pos.xy;
  uint fx = uint(u.d.x + 0.5);
  uint seed = uint(u.c.w);
  vec4 rect = u.imgRect;
  vec3 outc;
  bool inImg = all(greaterThanEqual(gpx, rect.xy)) && all(lessThan(gpx, rect.xy + rect.zw));
  bool border = u.k.z > 0.5;
  if (border && inImg) {
    float rad = 0.4 * max(rect.z, rect.w) / 36.0;
    if (u.o.y > 0.5) rad = 0.25 * max(rect.z, rect.w) / 5.79;
    if (u.o.z > 0.5) rad = 0.0;
    vec2 q = abs(gpx - (rect.xy + rect.zw * 0.5)) - (rect.zw * 0.5 - rad);
    inImg = length(max(q, vec2(0.0))) <= rad;
  }
  if (!inImg) {
    if (fx == FX_PRINT) outc = printPaper(gpx);
    else if (border && u.o.z > 0.5) outc = plateFrame(gpx);
    else if (border && u.o.y > 0.5) outc = super8Rebate(gpx);
    else outc = border ? filmRebate(gpx) : frameColor(gpx);
  } else {
    vec2 imgLocal = gpx - rect.xy;
    vec2 srcP = imgLocal + u.b.zw;
    vec2 uvImg = imgLocal / rect.zw;
    vec2 uvSrc = srcP / u.c.xy;
    vec2 pf = imgLocal * u.c.z;
    vec3 res;
    if (fx == FX_VHS || fx == FX_CRT) res = vhsPath(uvImg, gpx);
    else if (fx == FX_CCD) res = ccdPath(uvImg);
    else if (fx == FX_RISO) res = risoPath(srcP, pf, imgLocal);
    else if (fx == FX_HALFTONE) res = halftonePath(srcP, pf, imgLocal);
    else if (fx == FX_TINTYPE) res = tintypePath(srcP, uvImg, uvSrc, pf, imgLocal);
    else res = filmPath(fx, srcP, uvImg, uvSrc, pf, imgLocal);
    vec3 o = linearToSrgb(srcAt(srcP));
    outc = mix(o, res, u.d.y);
    if (gpx.x < u.d.z * u.a.z) outc = o;
  }
  if (u.d.z > 0.0 && abs(gpx.x - u.d.z * u.a.z) < 1.0) outc = vec3(0.92);
  float dz = (hash01(ivec2(gpx), seed ^ 0xabcdefu) - hash01(ivec2(gpx), seed ^ 0x123457u)) / 255.0;
  return vec4(clamp(outc + dz, vec3(0.0), vec3(1.0)), 1.0);
}
