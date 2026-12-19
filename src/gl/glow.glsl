// Versión WebGL2 de glow.wgsl.
uniform vec4 g0; // xy: tamaño de salida, zw: dirección del desenfoque
uniform vec4 g1; // x: sigma, y: umbral, z: exposición, w: conservar color
uniform sampler2D src;

vec4 threshold(vec4 pos) {
  vec2 uv = pos.xy / g0.xy;
  vec3 c = textureLod(src, uv, 0.0).rgb * g1.z;
  float l = luma(c);
  float w = smoothstep(g1.y, max(g1.y + 0.15, 1.0), l);
  float k = w * (0.5 + 0.5 * w);
  vec3 col = (g1.w > 0.5 ? c : vec3(l)) * k;
  return vec4(col, 1.0);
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
