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
uniform vec2 uC1;
uniform vec2 uC2;
uniform vec2 uC3;
uniform vec3 uR;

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
  vec2 p = frag / uSize.y;
  float t = uTime * 0.06;

  vec2 warp = vec2(0.0);
  if (uDetail > 0.5) {
    warp = (vec2(noise(p * 2.2 + t), noise(p * 2.2 - t + 7.0)) - 0.5) * 0.18;
  }
  vec2 q = p + warp;

  vec3 col = uBase.rgb;
  col = mix(col, uBlob1.rgb, blob(q, uC1, uR.x) * uBlob1.a);
  col = mix(col, uBlob2.rgb, blob(q, uC2, uR.y) * uBlob2.a);
  col = mix(col, uBlob3.rgb, blob(q, uC3, uR.z) * uBlob3.a);

  vec2 v = frag / uSize - 0.5;
  col *= 1.0 - 0.6 * dot(v, v);

  float line = step(mod(frag.y, 3.0), 1.0);
  col *= 1.0 - 0.1 * line * uScan;

  float seed = uDetail > 0.5 ? mod(floor(uTime * 24.0), 113.0) : 0.0;
  col += (grainHash(frag + seed * vec2(37.17, 59.31)) - 0.5) * 0.06 * uGrain;

  fragColor = vec4(clamp(col, 0.0, 1.0), 1.0);
}
