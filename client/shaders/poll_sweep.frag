#version 460 core

#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform float uRemaining;
uniform float uTime;
uniform vec4 uSilver;
uniform vec4 uBase;

out vec4 fragColor;

const float PI = 3.14159265;

void main() {
  vec2 p = FlutterFragCoord().xy - uSize * 0.5;
  float r = min(uSize.x, uSize.y) * 0.5;
  float d = length(p);
  float disc = 1.0 - smoothstep(r - 1.0, r, d);

  // Clockwise from 12 o'clock, 0 → 1.
  float a = atan(p.x, -p.y) / (2.0 * PI);
  a = a < 0.0 ? a + 1.0 : a;
  float edge = 1.5 / max(d * 2.0 * PI, 1.0);
  float inSweep = 1.0 - smoothstep(uRemaining - edge, uRemaining, a);
  inSweep *= step(0.0005, uRemaining);

  float grain = 0.04 * sin(d * 1.7 + sin(a * 40.0) * 0.6);
  float sheen = 0.18 * cos((a - 0.12) * 2.0 * PI);
  float glintAngle = fract(uTime * 0.35);
  float g = abs(a - glintAngle);
  g = min(g, 1.0 - g);
  float glint = exp(-g * g * 900.0) * 0.35;
  float rim = smoothstep(r * 0.55, r, d) * 0.15;
  float leading = exp(-pow((uRemaining - a) / max(edge * 3.0, 0.01), 2.0)) * 0.25;

  vec3 metal = uSilver.rgb * (0.82 + sheen + grain - rim) + vec3(glint + leading);
  vec3 col = mix(uBase.rgb, metal, inSweep);
  float alpha = disc * mix(uBase.a, uSilver.a, inSweep);
  fragColor = vec4(col * alpha, alpha);
}
