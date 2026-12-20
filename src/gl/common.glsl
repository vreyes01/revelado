// Versión WebGL2 de common.wgsl. Las coordenadas de píxel crecen con la fila de memoria
// (fila 0 = arriba de la imagen), igual que en WebGPU.

float luma(vec3 c) { return dot(c, vec3(0.2126, 0.7152, 0.0722)); }

vec3 srgbToLinear(vec3 c) {
  vec3 lo = c / 12.92;
  vec3 hi = pow(max((c + 0.055) / 1.055, vec3(0.0)), vec3(2.4));
  return mix(hi, lo, vec3(lessThanEqual(c, vec3(0.04045))));
}

vec3 linearToSrgb(vec3 c) {
  vec3 x = max(c, vec3(0.0));
  vec3 lo = x * 12.92;
  vec3 hi = 1.055 * pow(x, vec3(1.0 / 2.4)) - 0.055;
  return mix(hi, lo, vec3(lessThanEqual(x, vec3(0.0031308))));
}

uint pcg(uint v) {
  uint s = v * 747796405u + 2891336453u;
  uint w = ((s >> ((s >> 28u) + 4u)) ^ s) * 277803737u;
  return (w >> 22u) ^ w;
}

uint hashU(ivec2 p, uint seed) {
  return pcg(uint(p.x + 1048576) ^ pcg(uint(p.y + 1048576) ^ pcg(seed)));
}

float hash01(ivec2 p, uint seed) { return float(hashU(p, seed)) * (1.0 / 4294967295.0); }

float hashGauss(ivec2 p, uint seed) {
  uint h1 = hashU(p, seed);
  uint h2 = pcg(h1);
  uint h3 = pcg(h2);
  return ((float(h1) + float(h2) + float(h3)) * (1.0 / 4294967295.0) - 1.5) * 2.0;
}

float valueNoise(vec2 x, uint seed) {
  ivec2 i = ivec2(floor(x));
  vec2 f = fract(x);
  vec2 w = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
  float a = hashGauss(i, seed);
  float b = hashGauss(i + ivec2(1, 0), seed);
  float c = hashGauss(i + ivec2(0, 1), seed);
  float d = hashGauss(i + ivec2(1, 1), seed);
  return mix(mix(a, b, w.x), mix(c, d, w.x), w.y);
}
