#version 460 core
// "Filtro Editaí" — prévia ao vivo da câmera (ImageFilter.shader).
// Mesma conta de GradeRenderer.swift (iPhone) e Grade.kt (Android).
// Ordem dos valores: gradeUniformOrder em editai_grade.dart.
#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform vec4 uA; // exposure, contrast, highlights, shadows
uniform vec4 uB; // whites, blacks, temperature, tint
uniform vec4 uC; // saturation, vibrance, fade, vignette
uniform vec4 uD; // shadowsHue, shadowsSat, highlightsHue, highlightsSat
uniform vec4 uE; // grain, sharpness, clarity, _
uniform vec4 uHueA; // HSL matiz: vermelho, laranja, amarelo, verde
uniform vec4 uHueB; // ciano, azul, roxo, magenta
uniform vec4 uSatA;
uniform vec4 uSatB;
uniform vec4 uLumA;
uniform vec4 uLumB;
uniform sampler2D uTexture;

out vec4 fragColor;

const vec3 W = vec3(0.2126, 0.7152, 0.0722);

float sstep(float x) { return x * x * (3.0 - 2.0 * x); }

vec3 toneCurve(vec3 x) {
  x = clamp(x, 0.0, 1.0);
  vec3 sw = 6.75 * x * (1.0 - x) * (1.0 - x);
  vec3 hw = 6.75 * x * x * (1.0 - x);
  vec3 y = x + 0.25 * uA.w * sw + 0.25 * uA.z * hw
         + 0.2 * uB.x * x * x * x + 0.2 * uB.y * (1.0 - x) * (1.0 - x) * (1.0 - x);
  y = clamp(y, 0.0, 1.0);
  float c = uA.y;
  if (c >= 0.0) {
    y = y + (y * y * (3.0 - 2.0 * y) - y) * c;
  } else {
    y = y + (0.5 + (y - 0.5) * 0.5 - y) * (-c);
  }
  return 0.12 * uC.z + y * (1.0 - 0.17 * uC.z);
}

vec3 hueRgb(float h) {
  vec3 k = vec3(0.0, 2.0 / 3.0, 1.0 / 3.0);
  return clamp(abs(fract(h + k) * 6.0 - 3.0) - 1.0, 0.0, 1.0);
}

vec3 rgb2hsv(vec3 c) {
  float mx = max(c.r, max(c.g, c.b));
  float mn = min(c.r, min(c.g, c.b));
  float d = mx - mn;
  float h = 0.0;
  if (d > 1e-6) {
    if (mx == c.r) {
      h = mod((c.g - c.b) / d, 6.0);
    } else if (mx == c.g) {
      h = (c.b - c.r) / d + 2.0;
    } else {
      h = (c.r - c.g) / d + 4.0;
    }
    h /= 6.0;
  }
  float s = mx > 1e-6 ? d / mx : 0.0;
  return vec3(h, s, mx);
}

vec3 hsv2rgb(vec3 c) {
  vec3 p = hueRgb(c.x);
  return c.z * (1.0 - c.y + c.y * p);
}

// Peso de cada uma das 8 cores (centros 0,30,60,120,180,225,270,315 graus).
void bandWeights(float h, out vec4 wa, out vec4 wb) {
  wa = vec4(0.0);
  wb = vec4(0.0);
  float t;
  t = h / (30.0 / 360.0);
  if (t <= 1.0) { wa.x += 1.0 - t; wa.y += t; }
  t = (h - 30.0 / 360.0) / (30.0 / 360.0);
  if (t >= 0.0 && t <= 1.0) { wa.y += 1.0 - t; wa.z += t; }
  t = (h - 60.0 / 360.0) / (60.0 / 360.0);
  if (t >= 0.0 && t <= 1.0) { wa.z += 1.0 - t; wa.w += t; }
  t = (h - 120.0 / 360.0) / (60.0 / 360.0);
  if (t >= 0.0 && t <= 1.0) { wa.w += 1.0 - t; wb.x += t; }
  t = (h - 180.0 / 360.0) / (45.0 / 360.0);
  if (t >= 0.0 && t <= 1.0) { wb.x += 1.0 - t; wb.y += t; }
  t = (h - 225.0 / 360.0) / (45.0 / 360.0);
  if (t >= 0.0 && t <= 1.0) { wb.y += 1.0 - t; wb.z += t; }
  t = (h - 270.0 / 360.0) / (45.0 / 360.0);
  if (t >= 0.0 && t <= 1.0) { wb.z += 1.0 - t; wb.w += t; }
  t = (h - 315.0 / 360.0) / (45.0 / 360.0);
  if (t >= 0.0 && t <= 1.0) { wb.w += 1.0 - t; wa.x += t; }
}

vec3 applyHsl(vec3 c) {
  vec3 hsv = rgb2hsv(clamp(c, 0.0, 1.0));
  vec4 wa;
  vec4 wb;
  bandWeights(hsv.x, wa, wb);
  float dh = dot(wa, uHueA) + dot(wb, uHueB);
  float ds = dot(wa, uSatA) + dot(wb, uSatB);
  float dl = dot(wa, uLumA) + dot(wb, uLumB);
  float h = fract(hsv.x + dh * (30.0 / 360.0));
  float s = clamp(hsv.y * (1.0 + ds), 0.0, 1.0);
  float v = clamp(hsv.z * (1.0 + 0.5 * dl * hsv.y), 0.0, 1.0);
  return hsv2rgb(vec3(h, s, v));
}

vec3 px(vec2 uv) { return texture(uTexture, uv).rgb; }

void main() {
  vec2 uv = FlutterFragCoord().xy / uSize;
#ifdef IMPELLER_TARGET_OPENGLES
  uv.y = 1.0 - uv.y;
#endif
  vec4 src = texture(uTexture, uv);
  vec3 c = src.rgb;
  float shortSide = min(uSize.x, uSize.y);

  // Nitidez e clareza (antes da cor, como no nativo).
  if (uE.y > 0.0) {
    vec2 o = 1.0 / uSize;
    vec3 blur = (px(uv + vec2(o.x, 0.0)) + px(uv - vec2(o.x, 0.0)) +
                 px(uv + vec2(0.0, o.y)) + px(uv - vec2(0.0, o.y))) * 0.25;
    c = c + uE.y * 1.0 * (c - blur);
  }
  if (uE.z > 0.0) {
    vec2 r = vec2(0.01 * shortSide) / uSize;
    vec3 blur = vec3(0.0);
    blur += px(uv + vec2(r.x, 0.0));
    blur += px(uv - vec2(r.x, 0.0));
    blur += px(uv + vec2(0.0, r.y));
    blur += px(uv - vec2(0.0, r.y));
    blur += px(uv + r * 0.7071);
    blur += px(uv - r * 0.7071);
    blur += px(uv + vec2(r.x, -r.y) * 0.7071);
    blur += px(uv + vec2(-r.x, r.y) * 0.7071);
    blur = (blur + c) / 9.0;
    c = c + uE.z * 0.6 * (c - blur);
  }

  c = c * exp2(uA.x);
  float t = uB.z;
  float ti = uB.w;
  c = c * vec3(1.0 + 0.18 * t + 0.06 * ti, 1.0 - 0.12 * ti, 1.0 - 0.18 * t + 0.06 * ti);
  c = toneCurve(c);

  float gray = dot(c, W);
  float s = max(c.r, max(c.g, c.b)) - min(c.r, min(c.g, c.b));
  float k = (1.0 + uC.x) * (1.0 + uC.y * (1.0 - s));
  c = gray + (c - gray) * k;

  c = applyHsl(c);

  float L = clamp(dot(c, W), 0.0, 1.0);
  vec3 sh = hueRgb(uD.x);
  sh -= dot(sh, W);
  vec3 hl = hueRgb(uD.z);
  hl -= dot(hl, W);
  c += sh * (0.25 * uD.y * (1.0 - L) * (1.0 - L)) + hl * (0.25 * uD.w * L * L);

  float d = length(uv - 0.5) * 1.41421356;
  float v = clamp((d - 0.3) / 0.7, 0.0, 1.0);
  c *= 1.0 - uC.w * 0.55 * sstep(v);

  if (uE.x > 0.0) {
    float cell = max(1.0, shortSide / 1100.0);
    vec2 p = floor(FlutterFragCoord().xy / cell);
    float n = fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453) - 0.5;
    c += uE.x * 0.10 * n;
  }

  fragColor = vec4(clamp(c, 0.0, 1.0) * src.a, src.a);
}
