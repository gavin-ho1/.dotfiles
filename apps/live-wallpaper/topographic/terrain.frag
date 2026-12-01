#version 300 es
precision highp float;

uniform vec3 iResolution;
uniform float iTime;
out vec4 o;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
vec3 aces(vec3 x) { return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), 0.0, 1.0); }
float sdRoundBox(vec2 p, vec2 c, vec2 b, float r) { vec2 q = abs(p - c) - b + r; return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r; }
float vnoise(vec2 p) {
  vec2 i = floor(p), f = fract(p);
  vec2 u = f * f * (3.0 - 2.0 * f);
  return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}
float fbm(vec2 p) {
  float s = 0.0, a = 0.5;
  mat2 m = mat2(1.6, 1.2, -1.2, 1.6);
  for (int i = 0; i < 5; i++) { s += a * vnoise(p); p = m * p; a *= 0.5; }
  return s;
}
// Independent terrain: time is the only changing input.
float height(vec2 p, float px) {
  vec2 q = p / (620.0 * px) + OFFSET;
  float t = iTime * 0.009;
  vec2 warp = vec2(fbm(q * 0.65 + vec2(t, -t * 0.7)),
                   fbm(q * 0.65 + vec2(8.3 - t * 0.6, 2.1 + t * 0.8)));
  return fbm(q + (warp - 0.5) * 1.8 + vec2(t * 0.3, -t * 0.2)) * 1.25;
}

void main() {
  vec2 fc = gl_FragCoord.xy;
  vec2 uv = fc / iResolution.xy;
  float px = iResolution.y / 1800.0;

  float h = height(fc, px);
  float v = h * DENSITY;
  float w = fwidth(v);
  float fm = fract(v);
  float minor = 1.0 - smoothstep(0.0, w * 1.1, min(fm, 1.0 - fm));
  float fi = fract(v / 5.0);
  float wi = fwidth(v / 5.0);
  float idx = 1.0 - smoothstep(0.0, wi * 2.0, min(fi, 1.0 - fi));
  float indexGlow = exp(-min(fi, 1.0 - fi) / (wi * 6.0));

  // Hill-shading from the height gradient
  vec3 nrm = normalize(vec3(-dFdx(h) * 900.0 * px, -dFdy(h) * 900.0 * px, 1.0));
  float shade = dot(nrm, normalize(vec3(-0.5, 0.6, 0.65)));

  
  float near = 0.0;
  vec3 cool = LINE_COLOR;
  vec3 warm = vec3(1.0, 0.68, 0.38);
  vec3 lc = mix(cool, warm, near);

  vec3 col = mix(GROUND_LOW, GROUND_HIGH, clamp(h * 0.5, 0.0, 1.0));
  col *= 0.75 + 0.45 * shade;
  col += lc * (minor * (0.16 + 0.22 * near) + idx * (0.38 + 0.3 * near) + indexGlow * 0.05 * (0.4 + 0.5 * near));
  col += warm * near * 0.02;

  float vig = smoothstep(1.3, 0.3, length((uv - 0.5) * vec2(iResolution.x / iResolution.y, 1.0)));
  col *= 0.65 + 0.35 * vig;
  o = vec4(aces(col * 1.2) + (hash(fc) - 0.5) / 255.0, 1.0);
}