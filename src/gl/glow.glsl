// Versión WebGL2 de glow.wgsl.
uniform vec4 g0; // xy: tamaño de salida, zw: dirección del desenfoque
uniform vec4 g1; // x: sigma, y: umbral, z: exposición, w: conservar color
uniform sampler2D src;

vec4 threshold(vec4 pos) {
  // Se promedian varias muestras por texel: así las luces chicas no se pierden al reducir.
  int n = int(clamp(ceil(float(textureSize(src, 0).x) / g0.x * 0.5), 1.0, 4.0));
  vec3 acc = vec3(0.0);
  for (int y = 0; y < n; y++) {
    for (int x = 0; x < n; x++) {
      vec2 uv = (pos.xy - 0.5 + (vec2(float(x), float(y)) + 0.5) / float(n)) / g0.xy;
      vec3 c = textureLod(src, uv, 0.0).rgb * g1.z;
      float l = luma(c);
      float w = smoothstep(g1.y, max(g1.y + 0.15, 1.0), l);
      acc += (g1.w > 0.5 ? c : vec3(l)) * w * (0.5 + 0.5 * w);
    }
  }
  return vec4(acc / float(n * n), 1.0);
}

vec4 blur(vec4 pos) {
  ivec2 size = textureSize(src, 0);
  ivec2 p = ivec2(pos.xy);
  int r = int(ceil(g1.x * 3.0));
  float inv = 1.0 / (2.0 * g1.x * g1.x);
  vec3 acc = vec3(0.0);
  float wsum = 0.0;
  for (int i = -r; i <= r; i++) {
    ivec2 q = clamp(p + ivec2(g0.zw) * i, ivec2(0), size - 1);
    float w = exp(-float(i * i) * inv);
    acc += texelFetch(src, q, 0).rgb * w;
    wsum += w;
  }
  return vec4(acc / wsum, 1.0);
}

vec4 copyPass(vec4 pos) {
  vec2 uv = pos.xy / g0.xy;
  return vec4(textureLod(src, uv, 0.0).rgb * g1.z, 1.0);
}

// Destello anamórfico: cada luz compacta se estira a lo ancho. Las zonas claras grandes
// (cielo, ventanas) se descuentan comparando con las filas de arriba y abajo.
float compactLight(ivec2 p, ivec2 size) {
  float c = texelFetch(src, clamp(p, ivec2(0), size - 1), 0).r;
  if (c < 0.02) return 0.0;
  float a = texelFetch(src, clamp(p + ivec2(0, 5), ivec2(0), size - 1), 0).r + texelFetch(src, clamp(p - ivec2(0, 5), ivec2(0), size - 1), 0).r
    + texelFetch(src, clamp(p + ivec2(0, 9), ivec2(0), size - 1), 0).r + texelFetch(src, clamp(p - ivec2(0, 9), ivec2(0), size - 1), 0).r;
  return max(c - 0.5 * a, 0.0);
}

vec4 streak(vec4 pos) {
  ivec2 size = textureSize(src, 0);
  ivec2 p = ivec2(pos.xy);
  int r = int(ceil(g1.x * 3.5));
  float acc = 0.0;
  for (int i = -r; i <= r; i++) {
    acc += compactLight(p + ivec2(i, 0), size) * exp(-abs(float(i)) / g1.x);
  }
  return vec4(vec3(acc / (2.0 * g1.x)), 1.0);
}
