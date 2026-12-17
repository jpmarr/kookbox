#version 460 core

#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform float uRadius;
uniform float uTime;
uniform vec4 uTint;
uniform float uCandy;
uniform float uGloss;
uniform float uSweep;

out vec4 fragColor;

float sdRoundRect(vec2 p, vec2 b, float r) {
  vec2 q = abs(p) - b + r;
  return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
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
  float a = clamp(alpha, 0.0, 1.0) * inside;
  fragColor = vec4(col * a, a);
}
