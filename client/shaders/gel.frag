#version 460 core

#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform float uRadius;
uniform float uTime;
uniform vec4 uTint;
uniform float uCandy;
uniform float uGloss;
uniform float uSweep;
uniform float uFrost;

out vec4 fragColor;

float sdRoundRect(vec2 p, vec2 b, float r) {
  vec2 q = abs(p) - b + r;
  return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

float hash(vec2 p) {
  return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
  vec2 i = floor(p);
  vec2 f = fract(p);
  f = f * f * (3.0 - 2.0 * f);
  return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// Rime thickest on the top edge, icicles hanging from it, a crystalline haze and twinkling grains.
float frostCover(vec2 p, float d) {
  float n = vnoise(p * 0.22) * 0.65 + vnoise(p * 0.9) * 0.35;
  float rim = exp(-max(-d, 0.0) / (1.2 + 2.5 * n));
  float cap = exp(-max(p.y, 0.0) / (1.5 + 3.5 * n));
  float k = p.x / 17.0;
  float h = hash(vec2(floor(k), 7.0));
  float w = 1.0 - abs(fract(k) - 0.5) * 2.0;
  float len = (3.0 + 10.0 * h) * step(0.5, h) * min(1.0, uSize.y / 140.0) * w * w * w;
  float icicle = (1.0 - smoothstep(len - 0.8, len + 0.8, p.y)) * step(0.15, w);
  vec2 g = floor(p / 3.0);
  float grain = step(0.994, hash(g)) * (0.5 + 0.5 * sin(uTime * 2.5 + hash(g + 3.1) * 6.2832));
  return clamp(max(rim * 0.7, max(cap * 0.9, icicle * 0.75)) + n * 0.05 + grain * 0.45, 0.0, 1.0);
}

void main() {
  vec2 p = FlutterFragCoord().xy;
  float radius = min(uRadius, min(uSize.x, uSize.y) * 0.5);
  float d = sdRoundRect(p - uSize * 0.5, uSize * 0.5, radius);
  float inside = 1.0 - smoothstep(-0.75, 0.75, d);
  float y = p.y / uSize.y;
  float rim = 1.0 - smoothstep(0.0, 1.5, abs(d + 0.75));

  float glossTop = radius * 0.15 / uSize.y;
  float band = smoothstep(glossTop, glossTop + 0.08, y) * (1.0 - smoothstep(0.2, 0.55, y));
  float sx = p.x / uSize.x - (fract(uTime * 0.12) * 2.0 - 0.5);
  float sweep = exp(-sx * sx * 30.0) * band * 0.3 * uSweep;

  vec3 col;
  float alpha;
  if (uCandy > 0.5) {
    vec3 hi = mix(uTint.rgb, vec3(1.0), 0.45);
    vec3 lo = uTint.rgb * 0.9;
    col = y < 0.5 ? mix(hi, uTint.rgb, y * 2.0) : mix(lo, mix(uTint.rgb, vec3(1.0), 0.12), (y - 0.5) * 2.0);
    col += vec3(band * 0.25 * uGloss + sweep);
    col = mix(col, vec3(1.0), rim * 0.35 * (1.0 - y));
    alpha = uTint.a;
  } else {
    float body = mix(0.14, 0.05, y);
    float gloss = band * 0.16 * uGloss;
    float glow = smoothstep(-min(uSize.y, uSize.x) * 0.18, 0.0, d) * 0.16;
    col = mix(vec3(1.0), uTint.rgb, glow / max(body + glow, 0.001));
    alpha = body + gloss + glow * uTint.a + rim * 0.22 + sweep;
    col = mix(col, vec3(1.0), (gloss + rim * 0.22 + sweep) / max(alpha, 0.001));
  }
  if (uFrost > 0.0) {
    float fa = frostCover(p, d) * 0.8 * uFrost;
    float a0 = clamp(alpha, 0.0, 1.0);
    float a1 = fa + a0 * (1.0 - fa);
    col = (vec3(0.93, 0.97, 1.0) * fa + col * a0 * (1.0 - fa)) / max(a1, 0.001);
    alpha = a1;
  }
  float a = clamp(alpha, 0.0, 1.0) * inside;
  fragColor = vec4(col * a, a);
}
