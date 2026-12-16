#version 460 core

#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform float uTime;
uniform vec4 uTintA;
uniform vec4 uTintB;
uniform float uOctaves;
uniform float uGrain;

out vec4 fragColor;

float hash(vec2 p) {
  p = fract(p * vec2(123.34, 456.21));
  p += dot(p, p + 45.32);
  return fract(p.x * p.y);
}

float noise(vec2 p) {
  vec2 i = floor(p);
  vec2 f = fract(p);
  vec2 u = f * f * (3.0 - 2.0 * f);
  return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
             mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm(vec2 p) {
  float v = 0.0;
  float a = 0.5;
  for (int i = 0; i < 6; i++) {
    if (float(i) >= uOctaves) {
      break;
    }
    v += a * noise(p);
    p = p * 2.03 + vec2(17.0, 9.0);
    a *= 0.5;
  }
  return v;
}

void main() {
  vec2 frag = FlutterFragCoord().xy;
  vec2 uv = frag / uSize;
  float t = uTime * 0.05;
  vec2 q = uv * vec2(uSize.x / uSize.y, 1.0) * 2.5;
  float warp = fbm(q * 0.5 - vec2(t));
  float n = fbm(q + vec2(t, -t * 0.7) + warp * 0.8);
  vec3 col = mix(uTintA.rgb, uTintB.rgb, clamp(n * 1.2 + uv.y * 0.4 - 0.2, 0.0, 1.0));
  float scan = 0.5 + 0.5 * sin(frag.y * 1.5708);
  col *= 1.0 - 0.05 * scan * uGrain;
  col += (hash(frag + fract(uTime) * 100.0) - 0.5) * 0.04 * uGrain;
  fragColor = vec4(col, 1.0);
}
