#version 460 core

#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform float uTime;
uniform vec4 uBase;
uniform vec4 uBlob1;
uniform vec4 uBlob2;
uniform vec4 uBlob3;
uniform float uGrain;
uniform float uScan;
uniform float uDetail;

out vec4 fragColor;

float hash(vec2 p) {
  p = fract(p * vec2(123.34, 456.21));
  p += dot(p, p + 45.32);
  return fract(p.x * p.y);
}

float grainHash(vec2 p) {
  vec3 p3 = fract(vec3(p.xyx) * 0.1031);
  p3 += dot(p3, p3.yzx + 33.33);
  return fract((p3.x + p3.y) * p3.z);
}

float noise(vec2 p) {
  vec2 i = floor(p);
  vec2 f = fract(p);
  vec2 u = f * f * (3.0 - 2.0 * f);
  return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
             mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float blob(vec2 p, vec2 c, float r) {
  vec2 d = p - c;
  return exp(-dot(d, d) / (r * r));
}

void main() {
  vec2 frag = FlutterFragCoord().xy;
  float aspect = uSize.x / uSize.y;
  vec2 p = frag / uSize.y;
  float t = uTime * 0.06;

  vec2 warp = vec2(0.0);
  if (uDetail > 0.5) {
    warp = (vec2(noise(p * 2.2 + t), noise(p * 2.2 - t + 7.0)) - 0.5) * 0.18;
  }
  vec2 q = p + warp;

  vec2 c1 = vec2(aspect * 0.08 + 0.10 * sin(t * 1.3), 0.06 + 0.06 * cos(t * 1.1));
  vec2 c2 = vec2(aspect * 0.96 + 0.06 * cos(t * 0.9), 0.38 + 0.08 * sin(t * 1.2));
  vec2 c3 = vec2(aspect * 0.35 + 0.12 * sin(t * 0.7 + 2.0), 1.05 + 0.05 * cos(t * 0.8));

  vec3 col = uBase.rgb;
  col = mix(col, uBlob1.rgb, blob(q, c1, 0.13) * uBlob1.a);
  col = mix(col, uBlob2.rgb, blob(q, c2, 0.13) * uBlob2.a);
  col = mix(col, uBlob3.rgb, blob(q, c3, 0.14) * uBlob3.a);

  vec2 v = frag / uSize - 0.5;
  col *= 1.0 - 0.6 * dot(v, v);

  float line = step(mod(frag.y, 3.0), 1.0);
  col *= 1.0 - 0.1 * line * uScan;

  float seed = uDetail > 0.5 ? mod(floor(uTime * 24.0), 113.0) : 0.0;
  col += (grainHash(frag + seed * vec2(37.17, 59.31)) - 0.5) * 0.06 * uGrain;

  fragColor = vec4(clamp(col, 0.0, 1.0), 1.0);
}
