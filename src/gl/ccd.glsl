// Versión WebGL2 de ccd.wgsl. u.a.zw es el tamaño de la imagen de la cámara.
uniform sampler2D src;

vec3 ld(ivec2 p) {
  ivec2 dims = textureSize(src, 0);
  return texelFetch(src, clamp(p, ivec2(0), dims - 1), 0).rgb;
}

vec4 ccdSensor(vec4 pos) {
  ivec2 p = ivec2(pos.xy);
  vec2 dims = u.a.zw;
  uint seed = uint(u.c.w);
  vec3 lin = ld(p) * u.d.w;
  float t = u.e.x;
  vec3 wb = vec3(1.0 + 0.12 * t, 1.0, 1.0 - 0.12 * t) * vec3(0.95, 1.0, 1.07);
  wb /= luma(wb);
  vec3 v = linearToSrgb(lin * wb);
  v = clamp((v - 0.5) * 1.15 + 0.515, vec3(0.0), vec3(1.0));
  float lv = luma(v);
  v = clamp(mix(vec3(lv), v, 1.12), vec3(0.0), vec3(1.0));

  float near = 0.0;
  for (int k = 1; k <= 3; k++) {
    int r = k * 2;
    near = max(near, luma(ld(p + ivec2(r, 0))));
    near = max(near, luma(ld(p - ivec2(r, 0))));
    near = max(near, luma(ld(p + ivec2(0, r))));
    near = max(near, luma(ld(p - ivec2(0, r))));
  }
  float fringe = smoothstep(0.85, 0.98, near * u.d.w) * (1.0 - smoothstep(0.6, 0.9, luma(lin * u.d.w)));
  v = clamp(v + vec3(0.22, 0.0, 0.32) * fringe * 0.7, vec3(0.0), vec3(1.0));

  float shade = pow(1.0 - luma(v), 1.6);
  vec3 n = vec3(hashGauss(p, seed), hashGauss(p, seed + 1u), hashGauss(p, seed + 2u));
  v += (n * 0.75 + vec3(hashGauss(p, seed + 3u)) * 0.45) * 0.05 * u.g.w * shade;

  if (u.date.w > 0.5) {
    float ch = min(dims.x, dims.y) * 0.042;
    vec2 origin = vec2(dims.x * 0.94 - DATE_WIDTH * ch, dims.y * 0.91 - ch);
    float d = dateDist((pos.xy - origin) / ch, uint(u.date.x) % 100u, uint(u.date.y), uint(u.date.z), 0.0, true);
    float px = 1.0 / ch;
    float core = 1.0 - smoothstep(0.065 - px, 0.065 + px, d);
    v = mix(v, vec3(1.0, 0.58, 0.12), core);
  }
  return vec4(clamp(v, vec3(0.0), vec3(1.0)), 1.0);
}

vec4 ccdYcc(vec4 pos) {
  ivec2 p = ivec2(pos.xy);
  vec3 c = ld(p);
  vec3 n1 = (ld(p + ivec2(1, 0)) + ld(p - ivec2(1, 0)) + ld(p + ivec2(0, 1)) + ld(p - ivec2(0, 1))) * 0.25;
  vec3 n2 = (ld(p + ivec2(2, 0)) + ld(p - ivec2(2, 0)) + ld(p + ivec2(0, 2)) + ld(p - ivec2(0, 2))) * 0.25;
  vec3 s = c + u.h.x * (0.9 * (c - n1) + 0.45 * (c - n2));
  float y = dot(s, vec3(0.299, 0.587, 0.114));
  ivec2 b = (p / 2) * 2;
  vec3 c4 = (ld(b) + ld(b + ivec2(1, 0)) + ld(b + ivec2(0, 1)) + ld(b + ivec2(1, 1))) * 0.25;
  float cb = dot(c4, vec3(-0.168736, -0.331264, 0.5));
  float cr = dot(c4, vec3(0.5, -0.418688, -0.081312));
  return vec4(y * 255.0 - 128.0, cb * 255.0, cr * 255.0, 1.0);
}

const float PI16 = 0.19634954;
float cfac(int k) { return k == 0 ? 0.35355339 : 0.5; }

const float QY[64] = float[64](
  16., 11., 10., 16., 24., 40., 51., 61., 12., 12., 14., 19., 26., 58., 60., 55.,
  14., 13., 16., 24., 40., 57., 69., 56., 14., 17., 22., 29., 51., 87., 80., 62.,
  18., 22., 37., 56., 68., 109., 103., 77., 24., 35., 55., 64., 81., 104., 113., 92.,
  49., 64., 78., 87., 103., 121., 120., 101., 72., 92., 95., 98., 112., 100., 103., 99.);
const float QC[64] = float[64](
  17., 18., 24., 47., 99., 99., 99., 99., 18., 21., 26., 66., 99., 99., 99., 99.,
  24., 26., 56., 99., 99., 99., 99., 99., 47., 66., 99., 99., 99., 99., 99., 99.,
  99., 99., 99., 99., 99., 99., 99., 99., 99., 99., 99., 99., 99., 99., 99., 99.,
  99., 99., 99., 99., 99., 99., 99., 99., 99., 99., 99., 99., 99., 99., 99., 99.);

vec4 dctRows(vec4 pos) {
  ivec2 p = ivec2(pos.xy);
  int fu = p.x % 8;
  int base = p.x - fu;
  vec3 acc = vec3(0.0);
  for (int k = 0; k < 8; k++) acc += ld(ivec2(base + k, p.y)) * cos(float((2 * k + 1) * fu) * PI16);
  return vec4(acc * cfac(fu), 1.0);
}

vec4 dctColsQuant(vec4 pos) {
  ivec2 p = ivec2(pos.xy);
  int fv = p.y % 8;
  int base = p.y - fv;
  vec3 acc = vec3(0.0);
  for (int k = 0; k < 8; k++) acc += ld(ivec2(p.x, base + k)) * cos(float((2 * k + 1) * fv) * PI16);
  acc *= cfac(fv);
  float q = clamp(u.h.y, 5.0, 98.0);
  float scale = q < 50.0 ? 5000.0 / q : 200.0 - 2.0 * q;
  int idx = fv * 8 + p.x % 8;
  float qy = max(floor((QY[idx] * scale + 50.0) / 100.0), 1.0);
  float qc = max(floor((QC[idx] * scale + 50.0) / 100.0), 1.0);
  vec3 qv = vec3(qy, qc, qc);
  return vec4(round(acc / qv) * qv, 1.0);
}

vec4 idctCols(vec4 pos) {
  ivec2 p = ivec2(pos.xy);
  int k = p.y % 8;
  int base = p.y - k;
  vec3 acc = vec3(0.0);
  for (int v = 0; v < 8; v++) acc += cfac(v) * ld(ivec2(p.x, base + v)) * cos(float((2 * k + 1) * v) * PI16);
  return vec4(acc, 1.0);
}

vec4 idctRows(vec4 pos) {
  ivec2 p = ivec2(pos.xy);
  int k = p.x % 8;
  int base = p.x - k;
  vec3 acc = vec3(0.0);
  for (int w = 0; w < 8; w++) acc += cfac(w) * ld(ivec2(base + w, p.y)) * cos(float((2 * k + 1) * w) * PI16);
  float y = (acc.x + 128.0) / 255.0;
  float cb = acc.y / 255.0;
  float cr = acc.z / 255.0;
  vec3 rgb = vec3(y + 1.402 * cr, y - 0.344136 * cb - 0.714136 * cr, y + 1.772 * cb);
  return vec4(clamp(rgb, vec3(0.0), vec3(1.0)), 1.0);
}
