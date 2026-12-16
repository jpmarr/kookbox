#version 460 core

#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform float uRadius;
uniform float uTime;
uniform vec4 uTint;

out vec4 fragColor;

float sdRoundRect(vec2 p, vec2 b, float r) {
  vec2 q = abs(p) - b + r;
  return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

void main() {
  vec2 p = FlutterFragCoord().xy;
  float d = sdRoundRect(p - uSize * 0.5, uSize * 0.5, uRadius);
  float inside = 1.0 - smoothstep(-0.75, 0.75, d);
  float y = p.y / uSize.y;
  vec3 base = uTint.rgb * (0.8 + 0.35 * (1.0 - y));
  float band = smoothstep(0.02, 0.08, y) * (1.0 - smoothstep(0.36, 0.5, y));
  float spec = band * 0.5 * (1.0 - 0.4 * y);
  float sx = p.x / uSize.x - (fract(uTime * 0.15) * 1.8 - 0.4);
  float sweep = exp(-sx * sx * 40.0) * band * 0.35;
  float glow = smoothstep(-uSize.y * 0.3, 0.0, d) * 0.3;
  vec3 col = base + vec3(spec + sweep) + uTint.rgb * glow;
  float a = inside * uTint.a;
  fragColor = vec4(col * a, a);
}
