import type { Art, RGB, Sprite } from './art';
import { isoX, isoY } from './core';
import type { RoomArt } from './paint';
import { BINS, ROWS } from './shadow';

/**
 * Deferred 2.5D renderer.
 *
 * Every pixel of the low-resolution frame knows its colour, which way its
 * surface faces and where in the room it is. Lights are then added per pixel
 * with shadows of true height, quantised, and only after that come flames,
 * danger marks and other things that shine by themselves.
 */
const HEAD = `#version 300 es
precision highp float; precision highp int; precision highp sampler2D; precision highp isampler2D;
#define C 0.70710678
#define TAU 6.2831853
const float B4[16] = float[16](0.,8.,2.,10.,12.,4.,14.,6.,3.,11.,1.,9.,15.,7.,13.,5.);
float bayer(ivec2 p) { return (B4[((p.y & 3) << 2) | (p.x & 3)] + .5) / 16.; }
float h21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3. - 2. * f);
  return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y); }
`;
const VIEW = `uniform vec4 uView;
ivec2 roomPx() { return ivec2(int(gl_FragCoord.x) + int(uView.x), int(uView.w) - 1 - int(gl_FragCoord.y) + int(uView.y)); }
`;

const FULL_VS = `${HEAD}
void main() { vec2 p = vec2((gl_VertexID << 1) & 2, gl_VertexID & 2); gl_Position = vec4(p * 2. - 1., 0., 1.); }`;

const SPR_VS = `${HEAD}
layout(location=0) in vec2 q;
layout(location=1) in vec4 i0; layout(location=2) in vec4 i1; layout(location=3) in vec4 i2; layout(location=4) in vec4 i3;
layout(location=5) in vec4 i4; layout(location=6) in vec4 i5; layout(location=7) in vec4 i6;
uniform vec4 uView;
out vec2 vL; flat out vec4 v0, v2, v3, v4, v5, v6;
void main() {
  vL = mix(i1.xy, i1.zw, q);
  vec2 s = (i0.xy + vL - uView.xy) / uView.zw;
  gl_Position = vec4(s.x * 2. - 1., 1. - s.y * 2., 1. - (i0.z + 64.) / 1024., 1.);
  v0 = i0; v2 = i2; v3 = i3; v4 = i4; v5 = i5; v6 = i6;
}`;

/** Finds the atlas texel under a pixel after turning, leaning, rippling hems and lifting feet. */
const FETCH = `
uniform sampler2D uAtlas;
in vec2 vL; flat in vec4 v0, v2, v3, v4, v5, v6;
bool texel(out ivec2 at, out vec2 rot) {
  vec2 p = vL; rot = vec2(1., 0.);
  if (v3.z != 0.) { rot = vec2(cos(v3.z), sin(v3.z)); p = vec2(rot.x * p.x + rot.y * p.y, rot.x * p.y - rot.y * p.x); }
  p /= abs(v3.w);
  float ty = floor(p.y + v3.y);
  if (ty < 0. || ty >= v2.w) return false;
  float v = ty / v2.w, o = v4.x * (1. - v);
  if (v4.z > 0. && v > .55) o += sin(v4.y * 1.5707963 + ty * .28) * v4.z * (v - .55) / .45;
  p.x -= floor(o + .5);
  if (v3.w < 0.) p.x = -p.x;
  if (v4.w != 0. && v > .87) { ty += floor((p.x < 0. ? max(v4.w, 0.) : max(-v4.w, 0.)) + .5); if (ty >= v2.w) return false; }
  float tx = floor(p.x + v3.x);
  if (tx < 0. || tx >= v2.z) return false;
  at = ivec2(v2.xy + vec2(tx, ty));
  return true;
}
`;

const LIT_FS = `${HEAD}${VIEW}${FETCH}
uniform sampler2D uRelief;
layout(location=0) out vec4 oA; layout(location=1) out vec4 oN; layout(location=2) out ivec4 oP;
void main() {
  ivec2 rp = roomPx();
  int kind = int(floor(v0.w + .001));
  float em = fract(v0.w + .001);
  if (v6.w < 1. && bayer(rp) > v6.w) discard;
  vec3 col; vec3 n = vec3(0., 0., 1.);
  if (kind == 0 || kind == 4) {
    if (kind == 4 && vL.y > 1.) discard;
    ivec2 at; vec2 r;
    if (!texel(at, r)) discard;
    vec4 c = texelFetch(uAtlas, at, 0);
    if (c.a < .5) discard;
    vec4 m = texelFetch(uRelief, at, 0);
    col = c.rgb; n = m.xyz * 2. - 1.;
    if (v3.w < 0.) n.x = -n.x;
    n.xy = vec2(r.x * n.x + r.y * n.y, r.x * n.y - r.y * n.x);
    em = max(em, m.a);
    col = mix(col, v5.rgb, v5.a); em = max(em, v5.a);
  } else if (kind == 1) {
    col = v5.rgb; em = max(em, v5.a);
  } else if (kind == 2) {
    float d = length(vL) / v2.x;
    if (d >= 1. || (1. - d) * (1.15 - v2.y) < bayer(rp)) discard;
    col = v5.rgb; n = normalize(vec3(vL.x, -vL.y, v2.x * .8));
  } else {
    vec2 ab = v2.xy; float t = clamp(dot(vL, ab) / dot(ab, ab), 0., 1.);
    vec2 q = vL - ab * t; float hw = v2.z;
    float knob = min(length(vL), length(vL - ab));
    float d = min(length(q), knob - 1.6);
    if (d > hw + 1.) discard;
    vec2 nn = normalize(vec2(-ab.y, ab.x)); if (nn.y > 0.) nn = -nn;
    float s = clamp(dot(q, nn) / hw, -1., 1.);
    col = d > hw ? vec3(.08, .05, .055) : s > .2 ? vec3(.94, .87, .72) : s > -.5 ? vec3(.78, .69, .52) : vec3(.5, .41, .3);
    n = vec3(nn.x * s, -nn.y * s, sqrt(1. - s * s));
  }
  vec3 N = vec3(C * (n.x + n.z), C * (n.z - n.x), n.y);
  vec3 P = v6.xyz + vec3(C * vL.x, -C * vL.x, -vL.y);
  oA = vec4(col, em); oN = vec4(N * .5 + .5, 0.); oP = ivec4(ivec3(round(P * 8.)), 4);
}`;

const ROOM_FS = `${HEAD}${VIEW}
uniform sampler2D uA, uN; uniform isampler2D uP; uniform ivec2 uOrg;
layout(location=0) out vec4 oA; layout(location=1) out vec4 oN; layout(location=2) out ivec4 oP;
void main() {
  ivec2 t = roomPx() + uOrg, z = textureSize(uA, 0);
  if (t.x < 0 || t.y < 0 || t.x >= z.x || t.y >= z.y) discard;
  vec4 a = texelFetch(uA, t, 0);
  if (a.a < .5) discard;
  ivec4 p = texelFetch(uP, t, 0);
  int kind = p.w & 3;
  oA = vec4(a.rgb, float((p.w >> 2) & 255) / 255.);
  oN = texelFetch(uN, t, 0);
  oP = ivec4(p.xyz, kind);
  gl_FragDepth = kind == 3 ? 1. - (float(p.x + p.y) * .125 + 64.) / 2048. : .99999;
}`;

const LAMP_VS = `${HEAD}
layout(location=0) in vec2 q; layout(location=1) in vec4 a; layout(location=2) in vec4 b; layout(location=3) in vec4 c;
uniform vec4 uView; flat out vec4 vA, vB;
void main() {
  vec2 s = mix(c.xy, c.zw, q) - uView.xy;
  gl_Position = vec4(s.x / uView.z * 2. - 1., 1. - s.y / uView.w * 2., 0., 1.);
  vA = a; vB = b;
}`;

const LAMP_FS = `${HEAD}
uniform sampler2D uN, uShadow; uniform isampler2D uP; uniform int uStep;
flat in vec4 vA, vB; out vec4 o;
float shade(vec4 m, float D, float z) {
  float s = 0.;
  if (D > m.x) s = step(vA.z + (z - vA.z) * (m.x / D), m.y);
  if (D > m.z && vA.z + (z - vA.z) * (m.z / D) < m.w) s = max(s, .82 - .6 * clamp((D - m.z) / 170., 0., 1.));
  return s;
}
void main() {
  ivec2 px = ivec2(gl_FragCoord.xy) * uStep;
  ivec4 ip = texelFetch(uP, px, 0);
  if (ip.w == 0) discard;
  vec3 P = vec3(ip.xyz) * .125, L = vA.xyz - P;
  float f = 1. - (dot(L.xy, L.xy) + L.z * L.z * .5) / (vA.w * vA.w);
  if (f <= 0.) discard;
  f *= f;
  vec4 nn = texelFetch(uN, px, 0);
  vec3 N = normalize(nn.xyz * 2. - 1.), l = L / max(length(L), .001);
  float wrap = ip.w == 4 ? .42 : .2;
  float d = max(dot(N, l) * (1. - wrap) + wrap, 0.);
  if (vB.w >= 0.) {
    float D = length(L.xy), a = atan(-L.y, -L.x) / TAU * ${BINS}., s = 0.;
    int row = int(vB.w);
    for (int i = -1; i <= 1; i++) s += shade(texelFetch(uShadow, ivec2(int(floor(a + float(i) * 1.4)) & ${BINS - 1}, row), 0), D, P.z);
    d *= 1. - s / 3.;
  }
  if (nn.a > 0.) d += pow(max(dot(N, normalize(l + vec3(.612, .612, .5))), 0.), 40.) * nn.a * 2.6;
  o = vec4(vB.rgb * f * d / 3., 1.);
}`;

const COMP_FS = `${HEAD}${VIEW}
uniform sampler2D uA, uN, uL, uB; uniform isampler2D uP; uniform ivec2 uOrg;
uniform vec3 uAmb, uSky, uFog, uRim; uniform float uTime, uBake; uniform int uStep;
out vec4 o;
/** What lies under the monastery: mist, and rank upon rank of candles far below. */
vec3 abyss(vec2 rp) {
  vec2 s = rp - uView.xy;
  vec3 c = vec3(.035, .026, .03);
  float m = noise((s + uView.xy * .4) * vec2(.011, .024) + vec2(uTime * .03, 0.)) * .65 + noise((s + uView.xy * .55) * vec2(.03, .06) - vec2(uTime * .05, 0.)) * .35;
  c += uFog * floor(m * m * 7. + bayer(ivec2(rp)) - .3) / 7. * .62;
  for (int i = 0; i < 3; i++) {
    float f = .28 + .2 * float(i), k = 15. + 7. * float(i);
    vec2 p = floor(s + uView.xy * f), g = vec2(p.x + p.y * 2., p.y * 2. - p.x) / (k * 2.), id = floor(g);
    if (h21(id + float(i) * 19.) < .8 || noise(id * .21 + float(i) * 7.) < .46) continue;
    vec2 e = vec2(id.x - id.y, (id.x + id.y + 1.) * .5) * k, d = p - floor(e);
    float tw = .75 + .25 * sin(uTime * 5. + h21(id) * 40.), dim = .3 + .28 * float(i);
    if (abs(d.x) < 1. && d.y == 0.) c = vec3(1., .72, .34) * dim * tw * 1.5;
    else if (abs(d.x) < 1. && d.y > 0. && d.y < 3. + float(i)) c = vec3(.62, .5, .38) * dim;
    else { float q = length(d) / (3. + 2. * float(i)); if (q < 1. && (1. - q) > bayer(ivec2(rp)) * .9) c += vec3(.4, .2, .07) * dim * tw * .5; }
  }
  return c;
}
void main() {
  ivec2 px = ivec2(gl_FragCoord.xy), rp = roomPx();
  ivec4 ip = texelFetch(uP, px, 0);
  if (ip.w == 0) { o = vec4(abyss(vec2(rp)), 1.); return; }
  vec4 a = texelFetch(uA, px, 0);
  vec3 N = texelFetch(uN, px, 0).xyz * 2. - 1., P = vec3(ip.xyz) * .125;
  bool body = ip.w == 4;
  vec3 l = texelFetch(uL, px / uStep, 0).rgb * 3. + mix(uAmb, uSky, clamp(N.z * .5 + .5 + (body ? .25 : 0.), 0., 1.));
  ivec2 bp = (body ? ivec2(floor(vec2((P.x - P.y) * C, (P.x + P.y) * C * .5))) : rp) + uOrg;
  bp = clamp(bp, ivec2(0), textureSize(uB, 0) - 1);
  l += texelFetch(uB, bp, 0).rgb * uBake;
  // Overlapping candles keep their amber instead of clipping to yellow.
  float m = max(l.r, max(l.g, l.b));
  if (m > 1.) l = mix(l / m, vec3(1.), min(.34, (m - 1.) * .3));
  float steps = body ? 10. : 15.;
  l = floor(l * steps + (body ? .5 : bayer(rp))) / steps;
  vec3 c = mix(a.rgb * l, a.rgb, a.a);
  if (body) {
    // A thin cold edge lifts figures off the dark.
    if (texelFetch(uP, px + ivec2(0, 1), 0).w != 4) c += uRim;
    else if (texelFetch(uP, px + ivec2(1, 0), 0).w != 4 || texelFetch(uP, px - ivec2(1, 0), 0).w != 4) c += uRim * .5;
  }
  o = vec4(c, 1.);
}`;

const GLOW_FS = `${HEAD}${VIEW}${FETCH}
uniform sampler2D uL; uniform isampler2D uP; uniform float uTime; uniform int uStep;
out vec4 o;
void put(vec3 c, float a) { o = vec4(c * a, a); }
void main() {
  ivec2 rp = roomPx();
  int kind = int(floor(v0.w + .001));
  if (kind == 0) {
    ivec2 at; vec2 r;
    if (!texel(at, r)) discard;
    vec4 c = texelFetch(uAtlas, at, 0);
    if (c.a < .5) discard;
    put(mix(c.rgb, v5.rgb, v5.a), v6.w);
  } else if (kind == 1) put(v5.rgb, v5.a);
  else if (kind == 2) {
    float d = length(vL) / v2.x;
    if (d >= 1.) discard;
    o = vec4(v5.rgb * v5.a * floor((1. - d) * (1. - d) * 6. + bayer(rp)) / 6., 0.);
  } else if (kind == 3) {
    vec2 ab = v2.xy; float t = clamp(dot(vL, ab) / max(dot(ab, ab), .001), 0., 1.);
    if (length(vL - ab * t) > mix(v2.z, v2.w, t)) discard;
    put(v5.rgb, v5.a);
  } else if (kind == 4) {
    vec2 ab = v2.xy; float t = dot(vL, ab) / dot(ab, ab);
    float e = abs(dot(vL, normalize(vec2(-ab.y, ab.x)))) / mix(v2.z, v2.w, t);
    if (t < 0. || t > 1. || e > 1.) discard;
    float k = (1. - e * e) * smoothstep(0., .12, t) * (1. - t * t) * (.8 + .2 * noise(vL * .05 + uTime * .2));
    o = vec4(v5.rgb * v5.a * floor(k * 5. + bayer(rp)) / 5., 0.);
  } else {
    // Marks on the floor: measured in room space, so they lie flat and climb steps.
    ivec4 ip = texelFetch(uP, ivec2(gl_FragCoord.xy), 0);
    if (ip.w != 1) discard;
    vec2 w = vec2(ip.xy) * .125 - v6.xy;
    float len = length(w), k = v2.y;
    vec3 red = v5.rgb;
    if (kind == 5) {
      float d = len / v2.x; if (d >= 1.) discard;
      put(vec3(.02, .012, .02), v5.a * floor((1. - d * d) * 3. + bayer(rp)) / 3.);
    } else if (kind == 6) {
      if (abs(len - v2.x) > v2.y) discard;
      put(red, v5.a);
    } else if (kind == 7) {
      if (len > v2.x) discard;
      put(red, len > v2.x - 3.2 ? .95 : len < v2.x * k ? .5 : .24);
    } else if (kind == 8) {
      float q = atan(w.y, w.x) - v2.z; q = abs(mod(q + 3.14159265, TAU) - 3.14159265);
      if (len > v2.x || (q > v2.w && len > 3.)) discard;
      put(red, len > v2.x - 3.2 || (v2.w - q) * len < 2.8 ? .95 : len < v2.x * k ? .5 : .24);
    } else if (kind == 9) {
      vec2 ab = v2.xy; float t = dot(w, ab) / dot(ab, ab), e = abs(dot(w, normalize(vec2(-ab.y, ab.x))));
      if (t < 0. || t > 1. || e > v2.z) discard;
      put(red, e > v2.z - 2.8 ? .95 : e < v2.z * v2.w ? .5 : .24);
    } else if (kind == 10) {
      float a = atan(w.y, w.x), s = v2.y;
      float r = v2.x * (1. + .13 * sin(a * 3. + s) + .07 * sin(a * 5. - uTime * .8 + s)), d = len / r;
      if (d > 1.) discard;
      float lit = dot(texelFetch(uL, ivec2(gl_FragCoord.xy) / uStep, 0).rgb, vec3(1.)) * 1.2;
      float n = noise(w * .09 + vec2(uTime * .3, s)) + noise(w * .22 - vec2(0., uTime * .4)) * .5;
      vec3 c = d > .9 ? vec3(.07, .1, .08) : mix(vec3(.13, .21, .15), vec3(.24, .38, .2), step(.8 + bayer(rp) * .25, n));
      vec2 g = floor(w / 13.), b = fract(w / 13.) - .5; float q = h21(g + s), ph = fract(uTime * .4 + q * 7.);
      if (q > .55 && d < .8) { float br = length(b * 13.), bs = 1. + ph * 3.4; if (br < bs) c = br > bs - 1.1 ? vec3(.5, .66, .34) : vec3(.3, .46, .24); }
      put(c * (.62 + lit), .93);
    } else {
      float d = len / v2.x, n = noise(w * .16 + v2.y) * .6 + noise(w * .4 - v2.y) * .4;
      if (d > .75 + n * .3) discard;
      float hot = smoothstep(.5, .72, n + (1. - d) * .22) * (.7 + .3 * sin(uTime * 9. + n * 20.));
      put(mix(vec3(.09, .04, .035), vec3(1., .42, .1), floor(hot * 4. + bayer(rp)) / 4.), .85 * v2.z);
    }
  }
}`;

const POST_FS = `${HEAD}
uniform sampler2D uC, uV; uniform vec2 uSize; uniform vec4 uWash; uniform float uFade, uPulse, uSat, uTime, uMist;
out vec4 o;
void main() {
  ivec2 px = ivec2(gl_FragCoord.xy), q = ivec2(px.x, int(uSize.y) - 1 - px.y);
  vec3 c = texelFetch(uC, px, 0).rgb;
  c = mix(vec3(dot(c, vec3(.3, .59, .11))), c, uSat);
  c = mix(c, c * c * (3. - 2. * c), .3);
  // A thin ground mist that drifts across the room in slow banded wisps, dithered to the pixel grid.
  if (uMist > 0.) {
    vec2 w = vec2(float(q.x) + uTime * 9., float(q.y) - uTime * 2.2);
    float m = noise(w * vec2(.016, .05) + vec2(0., sin(uTime * .27) * 1.6)) * .62
            + noise(w * vec2(.045, .13) - vec2(uTime * 1.4, uTime * .3)) * .38;
    float low = smoothstep(.12, .92, float(q.y) / uSize.y);
    float band = smoothstep(.5, .86, m + low * .1);
    float a = floor(band * (0.55 + low * 0.45) * 6. + bayer(q)) / 6.;
    vec3 tint = mix(vec3(.66, .66, .68), vec3(.82, .78, .72), smoothstep(.45, .95, m));
    c = mix(c, tint, a * .17 * uMist);
  }
  vec2 e = min(vec2(q), uSize - 1. - vec2(q)) / (min(uSize.x, uSize.y) * .2);
  float k = min(1., pow(length(max(vec2(0.), 1. - e)), 1.8));
  c *= 1. - .78 * floor(k * 8. + bayer(q)) / 8.;
  if (uPulse > 0. && (q.x < 4 || q.y < 4 || q.x > int(uSize.x) - 5 || q.y > int(uSize.y) - 5)) c = mix(c, vec3(.5, .1, .11), uPulse);
  vec4 v = texelFetch(uV, q, 0);
  c = mix(c, v.rgb, v.a);
  c = mix(c, uWash.rgb, uWash.a);
  // Rooms change through a shutter of floor-shaped tiles.
  if (uFade > 0.) {
    vec2 g = abs(fract(vec2(float(q.x) + float(q.y) * 2., float(q.y) * 2. - float(q.x)) / 44.) - .5) * 2.;
    float far = distance(vec2(q), uSize * .5) / length(uSize);
    if (max(g.x, g.y) < clamp(uFade * 1.7 - (.5 - far) * 1.3, 0., 1.02) * 1.02 || uFade >= 1.) c = vec3(.043, .031, .035);
  }
  o = vec4(c, 1.);
}`;

export interface SprOpt {
  flip?: boolean;
  rot?: number;
  k?: number;
  /** Lean, in pixels at the top. */
  tilt?: number;
  /** Hem ripple. */
  wave?: number;
  amp?: number;
  /** Lifts one foot or the other. */
  step?: number;
  flash?: number;
  col?: RGB;
  /** Opacity. Lit drawings dither instead of blending. */
  a?: number;
  /** Light of its own, 0 to 0.9. */
  self?: number;
  /** Nudge in the depth order. */
  bias?: number;
  /** Hide whatever falls below the floor line. */
  clip?: boolean;
  dx?: number;
  dy?: number;
  px?: number;
  py?: number;
}
const NONE: SprOpt = {};
const WHITE: RGB = [1, 0.95, 0.82];
/** Depth key for things that must never be covered. */
export const NEAR = 1900;

export const MARK = { shadow: 5, ring: 6, circle: 7, cone: 8, line: 9, pool: 10, scorch: 11 } as const;

export interface Frame {
  amb: RGB;
  sky: RGB;
  fog: RGB;
  rim: RGB;
  time: number;
  bake: number;
  wash: RGB;
  washA: number;
  fade: number;
  pulse: number;
  sat: number;
  /** Atmospheric fog strength: 0 hides it, 1 is the normal thin drift. */
  mist: number;
}

class Batch {
  data: Float32Array;
  n = 0;
  vao: WebGLVertexArrayObject | null = null;
  buf: WebGLBuffer | null = null;
  constructor(readonly stride: number, cap = 512) {
    this.data = new Float32Array(stride * cap);
  }
  /** Room for one more instance; returns where to write it. */
  next() {
    const at = this.n * this.stride;
    if (at + this.stride > this.data.length) {
      const d = new Float32Array(this.data.length * 2);
      d.set(this.data);
      this.data = d;
    }
    this.n++;
    return at;
  }
}

interface Prog {
  p: WebGLProgram;
  u: Record<string, WebGLUniformLocation>;
}

export class Gfx {
  W = 0;
  H = 0;
  /** Set when the room textures have to be sent again. */
  stale = true;
  readonly shadow = new Float32Array(BINS * 4 * ROWS);
  private gl: WebGL2RenderingContext;
  private lit = new Batch(28);
  private fwd = new Batch(28, 1024);
  private lamps = new Batch(12, 128);
  /** 2 computes light on every other pixel, for machines that cannot keep up. */
  step = 1;
  private reach: [number, number] = [0, 0];
  private progs!: Record<'room' | 'lit' | 'lamp' | 'comp' | 'glow' | 'post', Prog>;
  private tex: Record<string, WebGLTexture> = {};
  private fbo: Record<string, WebGLFramebuffer> = {};
  private depth: WebGLRenderbuffer | null = null;
  private org: [number, number] = [0, 0];
  private camX = 0;
  private camY = 0;
  private art: Art;
  private lost = false;

  static create(canvas: HTMLCanvasElement, art: Art): Gfx | null {
    const gl = canvas.getContext('webgl2', { alpha: false, antialias: false, depth: false, stencil: false, powerPreference: 'high-performance' });
    if (!gl) return null;
    return new Gfx(canvas, gl, art);
  }

  private constructor(canvas: HTMLCanvasElement, gl: WebGL2RenderingContext, art: Art) {
    this.gl = gl;
    this.art = art;
    this.init();
    canvas.addEventListener('webglcontextlost', (e) => {
      e.preventDefault();
      this.lost = true;
    });
    canvas.addEventListener('webglcontextrestored', () => {
      this.lost = false;
      this.tex = {};
      this.fbo = {};
      this.depth = null;
      this.init();
      this.resize(this.W, this.H);
      this.stale = true;
    });
  }

  private init() {
    const { gl } = this;
    const prog = (vs: string, fs: string): Prog => {
      const p = gl.createProgram()!;
      for (const [type, src] of [[gl.VERTEX_SHADER, vs], [gl.FRAGMENT_SHADER, fs]] as [number, string][]) {
        const s = gl.createShader(type)!;
        gl.shaderSource(s, src);
        gl.compileShader(s);
        if (!gl.getShaderParameter(s, gl.COMPILE_STATUS) && !gl.isContextLost()) throw new Error(gl.getShaderInfoLog(s) ?? 'shader');
        gl.attachShader(p, s);
      }
      gl.linkProgram(p);
      if (!gl.getProgramParameter(p, gl.LINK_STATUS) && !gl.isContextLost()) throw new Error(gl.getProgramInfoLog(p) ?? 'link');
      const u: Prog['u'] = {};
      const n = gl.getProgramParameter(p, gl.ACTIVE_UNIFORMS) as number;
      for (let i = 0; i < n; i++) {
        const { name } = gl.getActiveUniform(p, i)!;
        u[name] = gl.getUniformLocation(p, name)!;
      }
      return { p, u };
    };
    this.progs = {
      room: prog(FULL_VS, ROOM_FS), lit: prog(SPR_VS, LIT_FS), lamp: prog(LAMP_VS, LAMP_FS),
      comp: prog(FULL_VS, COMP_FS), glow: prog(SPR_VS, GLOW_FS), post: prog(FULL_VS, POST_FS),
    };
    const quad = gl.createBuffer();
    gl.bindBuffer(gl.ARRAY_BUFFER, quad);
    gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([0, 0, 1, 0, 0, 1, 1, 1]), gl.STATIC_DRAW);
    for (const b of [this.lit, this.fwd, this.lamps]) {
      b.vao = gl.createVertexArray();
      gl.bindVertexArray(b.vao);
      gl.bindBuffer(gl.ARRAY_BUFFER, quad);
      gl.enableVertexAttribArray(0);
      gl.vertexAttribPointer(0, 2, gl.FLOAT, false, 0, 0);
      b.buf = gl.createBuffer();
      gl.bindBuffer(gl.ARRAY_BUFFER, b.buf);
      for (let i = 0; i < b.stride / 4; i++) {
        gl.enableVertexAttribArray(i + 1);
        gl.vertexAttribPointer(i + 1, 4, gl.FLOAT, false, b.stride * 4, i * 16);
        gl.vertexAttribDivisor(i + 1, 1);
      }
    }
    gl.bindVertexArray(null);
    const { gpu } = this.art;
    this.image('atlas', gl.RGBA8, gpu.w, gpu.h, gl.RGBA, gl.UNSIGNED_BYTE, new Uint8Array(gpu.col.buffer));
    this.image('relief', gl.RGBA8, gpu.w, gpu.h, gl.RGBA, gl.UNSIGNED_BYTE, new Uint8Array(gpu.rel.buffer));
    this.image('shadow', gl.RGBA32F, BINS, ROWS, gl.RGBA, gl.FLOAT, this.shadow);
    this.image('veins', gl.RGBA8, 1, 1, gl.RGBA, gl.UNSIGNED_BYTE, new Uint8Array(4));
  }

  private image(name: string, fmt: number, w: number, h: number, layout: number, type: number, data: ArrayBufferView | null) {
    const { gl } = this;
    if (this.tex[name]) gl.deleteTexture(this.tex[name]);
    const t = (this.tex[name] = gl.createTexture()!);
    gl.bindTexture(gl.TEXTURE_2D, t);
    gl.texImage2D(gl.TEXTURE_2D, 0, fmt, w, h, 0, layout, type, data);
    for (const k of [gl.TEXTURE_MIN_FILTER, gl.TEXTURE_MAG_FILTER]) gl.texParameteri(gl.TEXTURE_2D, k, gl.NEAREST);
    for (const k of [gl.TEXTURE_WRAP_S, gl.TEXTURE_WRAP_T]) gl.texParameteri(gl.TEXTURE_2D, k, gl.CLAMP_TO_EDGE);
    return t;
  }

  resize(W: number, H: number) {
    const { gl } = this;
    this.W = W;
    this.H = H;
    this.image('col', gl.RGBA8, W, H, gl.RGBA, gl.UNSIGNED_BYTE, null);
    this.image('nrm', gl.RGBA8, W, H, gl.RGBA, gl.UNSIGNED_BYTE, null);
    this.image('pos', gl.RGBA16I, W, H, gl.RGBA_INTEGER, gl.SHORT, null);
    this.image('light', gl.RGB10_A2, W, H, gl.RGBA, gl.UNSIGNED_INT_2_10_10_10_REV, null);
    this.image('frame', gl.RGBA8, W, H, gl.RGBA, gl.UNSIGNED_BYTE, null);
    if (this.depth) gl.deleteRenderbuffer(this.depth);
    this.depth = gl.createRenderbuffer();
    gl.bindRenderbuffer(gl.RENDERBUFFER, this.depth);
    gl.renderbufferStorage(gl.RENDERBUFFER, gl.DEPTH_COMPONENT24, W, H);
    const make = (name: string, cols: string[], depth: boolean) => {
      if (this.fbo[name]) gl.deleteFramebuffer(this.fbo[name]);
      const f = (this.fbo[name] = gl.createFramebuffer()!);
      gl.bindFramebuffer(gl.FRAMEBUFFER, f);
      cols.forEach((c, i) => gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0 + i, gl.TEXTURE_2D, this.tex[c], 0));
      if (depth) gl.framebufferRenderbuffer(gl.FRAMEBUFFER, gl.DEPTH_ATTACHMENT, gl.RENDERBUFFER, this.depth);
      gl.drawBuffers(cols.map((_, i) => gl.COLOR_ATTACHMENT0 + i));
    };
    make('scene', ['col', 'nrm', 'pos'], true);
    make('light', ['light'], false);
    make('frame', ['frame'], true);
    gl.bindFramebuffer(gl.FRAMEBUFFER, null);
  }

  veins(c: HTMLCanvasElement) {
    const { gl } = this;
    this.image('veins', gl.RGBA8, 1, 1, gl.RGBA, gl.UNSIGNED_BYTE, null);
    gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA8, gl.RGBA, gl.UNSIGNED_BYTE, c);
  }

  private sendRoom(a: RoomArt) {
    const { gl } = this;
    const sets: [string, number, number, number, ArrayBufferView][] = [
      ['rCol', gl.RGBA8, gl.RGBA, gl.UNSIGNED_BYTE, new Uint8Array(a.col.buffer)],
      ['rNrm', gl.RGBA8, gl.RGBA, gl.UNSIGNED_BYTE, new Uint8Array(a.nrm.buffer)],
      ['rPos', gl.RGBA16I, gl.RGBA_INTEGER, gl.SHORT, a.pos],
      ['rBake', gl.RGBA8, gl.RGBA, gl.UNSIGNED_BYTE, new Uint8Array(a.bake.buffer)],
    ];
    this.org = [a.ox, a.oy];
    if (this.stale) {
      this.stale = false;
      for (const [n, f, l, t, d] of sets) this.image(n, f, a.w, a.h, l, t, d);
    } else if (a.dirty) {
      const [x0, y0, x1, y1] = a.dirty;
      gl.pixelStorei(gl.UNPACK_ROW_LENGTH, a.w);
      gl.pixelStorei(gl.UNPACK_SKIP_PIXELS, x0);
      gl.pixelStorei(gl.UNPACK_SKIP_ROWS, y0);
      for (const [n, , l, t, d] of sets.slice(0, 3)) {
        gl.bindTexture(gl.TEXTURE_2D, this.tex[n]);
        gl.texSubImage2D(gl.TEXTURE_2D, 0, x0, y0, x1 - x0, y1 - y0, l, t, d);
      }
      gl.pixelStorei(gl.UNPACK_ROW_LENGTH, 0);
      gl.pixelStorei(gl.UNPACK_SKIP_PIXELS, 0);
      gl.pixelStorei(gl.UNPACK_SKIP_ROWS, 0);
    }
    a.dirty = null;
  }

  /* ------------------------------------------------------------- drawing */

  begin(camX: number, camY: number, w: number, h: number) {
    this.camX = camX;
    this.camY = camY;
    this.reach = [w, h];
    this.lit.n = this.fwd.n = this.lamps.n = 0;
  }

  private sprite(b: Batch, s: Sprite, x: number, y: number, z: number, o: SprOpt) {
    const k = o.k ?? 1;
    const px = o.px ?? s.ax;
    const py = o.py ?? s.ay;
    const dx = Math.round(o.dx ?? 0);
    const dy = Math.round(o.dy ?? 0);
    const d = b.data;
    const at = b.next();
    const D = b.data === d ? d : b.data;
    D[at] = Math.round(isoX(x, y)) + dx;
    D[at + 1] = Math.round(isoY(x, y, z)) + dy;
    D[at + 2] = x + y + 16 + (o.bias ?? 0);
    D[at + 3] = (o.clip ? 4 : 0) + (o.self ?? 0);
    if (o.rot) {
      const r = Math.ceil(Math.hypot(Math.max(px, s.w - px), Math.max(py, s.h - py)) * k) + 2;
      D[at + 4] = D[at + 5] = -r;
      D[at + 6] = D[at + 7] = r;
    } else {
      const l = o.flip ? s.w - px : px;
      const pad = o.tilt || o.amp ? 10 : 1;
      D[at + 4] = -Math.ceil(l * k) - pad;
      D[at + 5] = -Math.ceil(py * k) - 1;
      D[at + 6] = Math.ceil((s.w - l) * k) + pad;
      D[at + 7] = Math.ceil((s.h - py) * k) + 1;
    }
    D[at + 8] = s.u;
    D[at + 9] = s.v;
    D[at + 10] = s.w;
    D[at + 11] = s.h;
    D[at + 12] = px;
    D[at + 13] = py;
    D[at + 14] = o.rot ?? 0;
    D[at + 15] = o.flip ? -k : k;
    D[at + 16] = Math.round(o.tilt ?? 0);
    D[at + 17] = o.wave ?? 0;
    D[at + 18] = o.amp ?? 0;
    D[at + 19] = o.step ?? 0;
    const c = o.col ?? WHITE;
    D[at + 20] = c[0];
    D[at + 21] = c[1];
    D[at + 22] = c[2];
    D[at + 23] = o.flash ?? 0;
    D[at + 24] = x + dx * Math.SQRT1_2;
    D[at + 25] = y - dx * Math.SQRT1_2;
    D[at + 26] = z - dy;
    D[at + 27] = o.a ?? 1;
  }

  /** Generic instance: anchor in room pixels, box around it, shape numbers, colour, floor position. */
  private shape(
    b: Batch, sx: number, sy: number, key: number, kind: number, x0: number, y0: number, x1: number, y1: number,
    p0: number, p1: number, p2: number, p3: number, c: RGB, a: number, wx: number, wy: number, wz: number, dither = 1,
  ) {
    const at = b.next();
    const D = b.data;
    D[at] = sx;
    D[at + 1] = sy;
    D[at + 2] = key;
    D[at + 3] = kind;
    D[at + 4] = x0;
    D[at + 5] = y0;
    D[at + 6] = x1;
    D[at + 7] = y1;
    D[at + 8] = p0;
    D[at + 9] = p1;
    D[at + 10] = p2;
    D[at + 11] = p3;
    D[at + 20] = c[0];
    D[at + 21] = c[1];
    D[at + 22] = c[2];
    D[at + 23] = a;
    D[at + 24] = wx;
    D[at + 25] = wy;
    D[at + 26] = wz;
    D[at + 27] = dither;
  }

  /** A drawing standing in the room, lit by it. */
  spr(s: Sprite, x: number, y: number, z: number, o: SprOpt = NONE) {
    this.sprite(this.lit, s, x, y, z, o);
  }

  /** A drawing that shines by itself. */
  glow(s: Sprite, x: number, y: number, z: number, o: SprOpt = NONE) {
    this.sprite(this.fwd, s, x, y, z, o);
  }

  /** Lit pixel block. */
  dot(x: number, y: number, z: number, w: number, h: number, c: RGB, em = 0, bias = 0, dx = 0, dy = 0) {
    this.shape(this.lit, Math.round(isoX(x, y)) + dx, Math.round(isoY(x, y, z)) + dy, x + y + 16 + bias, 1, 0, 0, w, h, 0, 0, 0, 0, c, em, x, y, z - dy);
  }

  puff(x: number, y: number, z: number, r: number, k: number, c: RGB, em = 0) {
    this.shape(this.lit, Math.round(isoX(x, y)), Math.round(isoY(x, y, z)), x + y + 16, 2 + em, -r, -r, r, r, r, k, 0, 0, c, 0, x, y, z);
  }

  /** A long bone from a room pixel to another, at the depth of a floor position. */
  bone(sx: number, sy: number, ex: number, ey: number, hw: number, x: number, y: number, bias = 0, self = 0) {
    const [ax, ay, dx, dy] = [Math.round(sx), Math.round(sy), Math.round(ex - sx), Math.round(ey - sy)];
    const p = hw + 4;
    this.shape(
      this.lit, ax, ay, x + y + 16 + bias, 3 + self, Math.min(0, dx) - p, Math.min(0, dy) - p, Math.max(0, dx) + p, Math.max(0, dy) + p,
      dx || 0.01, dy, hw, 0, WHITE, 0, x, y, isoY(x, y) - ay,
    );
  }

  /** Point light. `row` is its shadow map, or -1. */
  lamp(x: number, y: number, z: number, r: number, c: RGB, k: number, row = -1) {
    // Only as tall as it needs to be: high for walls in reach, lower for bodies, deep past the near edges.
    const wall = r - Math.min(x, y);
    const edge = r - Math.min(this.reach[0] - x, this.reach[1] - y);
    const up = r * 0.5 + Math.min(r * 1.42 + z, wall > 0 ? Math.min(160, 84 + wall) : 84);
    const down = r * 0.5 + (edge > 0 ? Math.min(80, edge) : 2);
    const X = isoX(x, y);
    const Y = isoY(x, y);
    const [x0, y0, x1, y1] = [Math.floor(X - r), Math.floor(Y - up), Math.ceil(X + r), Math.ceil(Y + down)];
    if (x1 < this.camX || y1 < this.camY || x0 > this.camX + this.W || y0 > this.camY + this.H) return;
    const at = this.lamps.next();
    const D = this.lamps.data;
    D[at] = x;
    D[at + 1] = y;
    D[at + 2] = z;
    D[at + 3] = r;
    D[at + 4] = c[0] * k;
    D[at + 5] = c[1] * k;
    D[at + 6] = c[2] * k;
    D[at + 7] = row;
    D[at + 8] = x0;
    D[at + 9] = y0;
    D[at + 10] = x1;
    D[at + 11] = y1;
  }

  halo(x: number, y: number, z: number, r: number, c: RGB, a: number, dx = 0, dy = 0) {
    this.shape(this.fwd, Math.round(isoX(x, y) + dx), Math.round(isoY(x, y, z) + dy), NEAR, 2, -r, -r, r, r, r, 0, 0, 0, c, a, x, y, z);
  }

  /** Unlit pixel block. */
  fdot(sx: number, sy: number, w: number, h: number, c: RGB, a = 1, key = NEAR) {
    this.shape(this.fwd, Math.round(sx), Math.round(sy), key, 1, 0, 0, w, h, 0, 0, 0, 0, c, a, 0, 0, 0);
  }

  /** Unlit stroke between two room pixels, tapering from w0 to w1. */
  stroke(x0: number, y0: number, x1: number, y1: number, w0: number, w1: number, c: RGB, a = 1, key = NEAR) {
    const [ax, ay] = [Math.round(x0), Math.round(y0)];
    const [dx, dy, p] = [x1 - ax, y1 - ay, Math.ceil(Math.max(w0, w1)) + 1];
    this.shape(this.fwd, ax, ay, key, 3, Math.floor(Math.min(0, dx)) - p, Math.floor(Math.min(0, dy)) - p, Math.ceil(Math.max(0, dx)) + p, Math.ceil(Math.max(0, dy)) + p, dx, dy, w0, w1, c, a, 0, 0, 0);
  }

  /** Shaft of light through dusty air. */
  beam(x0: number, y0: number, x1: number, y1: number, w0: number, w1: number, c: RGB, a: number, key = NEAR) {
    const [ax, ay] = [Math.round(x0), Math.round(y0)];
    const [dx, dy, p] = [x1 - ax, y1 - ay, Math.ceil(Math.max(w0, w1)) + 1];
    this.shape(this.fwd, ax, ay, key, 4, Math.floor(Math.min(0, dx)) - p, Math.floor(Math.min(0, dy)) - p, Math.ceil(Math.max(0, dx)) + p, Math.ceil(Math.max(0, dy)) + p, dx, dy, w0, w1, c, a, 0, 0, 0);
  }

  /** Mark lying on the floor; r bounds it, p are the shape's own numbers. */
  mark(kind: number, x: number, y: number, r: number, c: RGB, a: number, p0 = r, p1 = 0, p2 = 0, p3 = 0) {
    const R = Math.ceil(r) + 2;
    this.shape(this.fwd, Math.round(isoX(x, y)), Math.round(isoY(x, y)), NEAR, kind, -R, -Math.ceil(R / 2) - 16, R, Math.ceil(R / 2) + 2, p0, p1, p2, p3, c, a, x, y, 0);
  }

  text(str: string, x: number, y: number, z: number, c: RGB, k = 1, a = 1) {
    const { font } = this.art;
    let w = 0;
    for (const ch of str) w += (font[ch]?.adv ?? 5) * k;
    for (const pass of ['line', 'fill'] as const) {
      let dx = -Math.round(w / 2);
      for (const ch of str) {
        const g = font[ch];
        if (g) this.sprite(this.fwd, g[pass], x, y, z, { dx: dx - (pass === 'line' ? 2 : 1) * k, dy: -(pass === 'line' ? 21 : 20) * k, px: 0, py: 0, k, bias: NEAR - x - y - 16, flash: pass === 'fill' ? 1 : 0, col: c, a });
        dx += (g?.adv ?? 5) * k;
      }
    }
  }

  /* -------------------------------------------------------------- output */

  private use(p: Prog, tex: Record<string, string>) {
    const { gl } = this;
    gl.useProgram(p.p);
    let i = 0;
    for (const [name, t] of Object.entries(tex)) {
      if (!p.u[name]) continue;
      gl.activeTexture(gl.TEXTURE0 + i);
      gl.bindTexture(gl.TEXTURE_2D, this.tex[t]);
      gl.uniform1i(p.u[name], i++);
    }
    if (p.u.uView) gl.uniform4f(p.u.uView, this.camX, this.camY, this.W, this.H);
    if (p.u.uStep) gl.uniform1i(p.u.uStep, this.step);
    if (p.u.uOrg) gl.uniform2i(p.u.uOrg, this.org[0], this.org[1]);
  }

  private flush(b: Batch) {
    if (!b.n) return;
    const { gl } = this;
    gl.bindVertexArray(b.vao);
    gl.bindBuffer(gl.ARRAY_BUFFER, b.buf);
    gl.bufferData(gl.ARRAY_BUFFER, b.data.subarray(0, b.n * b.stride), gl.DYNAMIC_DRAW);
    gl.drawArraysInstanced(gl.TRIANGLE_STRIP, 0, 4, b.n);
    gl.bindVertexArray(null);
  }

  finish(room: RoomArt, f: Frame) {
    if (this.lost || !this.W) return;
    const { gl, progs } = this;
    gl.activeTexture(gl.TEXTURE0);
    this.sendRoom(room);
    gl.bindTexture(gl.TEXTURE_2D, this.tex.shadow);
    gl.texSubImage2D(gl.TEXTURE_2D, 0, 0, 0, BINS, ROWS, gl.RGBA, gl.FLOAT, this.shadow);

    // Colour, facing and place of every pixel.
    gl.bindFramebuffer(gl.FRAMEBUFFER, this.fbo.scene);
    gl.viewport(0, 0, this.W, this.H);
    gl.disable(gl.BLEND);
    gl.enable(gl.DEPTH_TEST);
    gl.depthFunc(gl.LEQUAL);
    gl.depthMask(true);
    gl.clearBufferfv(gl.COLOR, 0, [0, 0, 0, 0]);
    gl.clearBufferfv(gl.COLOR, 1, [0.5, 0.5, 1, 0]);
    gl.clearBufferiv(gl.COLOR, 2, [0, 0, 0, 0]);
    gl.clearBufferfv(gl.DEPTH, 0, [1]);
    this.use(progs.room, { uA: 'rCol', uN: 'rNrm', uP: 'rPos' });
    gl.drawArrays(gl.TRIANGLES, 0, 3);
    this.use(progs.lit, { uAtlas: 'atlas', uRelief: 'relief' });
    this.flush(this.lit);

    // Light.
    gl.disable(gl.DEPTH_TEST);
    gl.bindFramebuffer(gl.FRAMEBUFFER, this.fbo.light);
    gl.clearBufferfv(gl.COLOR, 0, [0, 0, 0, 0]);
    gl.enable(gl.BLEND);
    gl.blendFunc(gl.ONE, gl.ONE);
    this.use(progs.lamp, { uN: 'nrm', uP: 'pos', uShadow: 'shadow' });
    gl.viewport(0, 0, Math.ceil(this.W / this.step), Math.ceil(this.H / this.step));
    this.flush(this.lamps);
    gl.viewport(0, 0, this.W, this.H);

    // Both together.
    gl.disable(gl.BLEND);
    gl.bindFramebuffer(gl.FRAMEBUFFER, this.fbo.frame);
    gl.depthMask(false);
    this.use(progs.comp, { uA: 'col', uN: 'nrm', uP: 'pos', uL: 'light', uB: 'rBake' });
    let { u } = progs.comp;
    gl.uniform3fv(u.uAmb, f.amb);
    gl.uniform3fv(u.uSky, f.sky);
    gl.uniform3fv(u.uFog, f.fog);
    gl.uniform3fv(u.uRim, f.rim);
    gl.uniform1f(u.uTime, f.time);
    gl.uniform1f(u.uBake, f.bake);
    gl.drawArrays(gl.TRIANGLES, 0, 3);

    // Whatever shines by itself, still hidden by what stands in front of it.
    gl.enable(gl.DEPTH_TEST);
    gl.enable(gl.BLEND);
    gl.blendFunc(gl.ONE, gl.ONE_MINUS_SRC_ALPHA);
    this.use(progs.glow, { uAtlas: 'atlas', uP: 'pos', uL: 'light' });
    gl.uniform1f(progs.glow.u.uTime, f.time);
    this.flush(this.fwd);

    gl.disable(gl.DEPTH_TEST);
    gl.disable(gl.BLEND);
    gl.bindFramebuffer(gl.FRAMEBUFFER, null);
    this.use(progs.post, { uC: 'frame', uV: 'veins' });
    ({ u } = progs.post);
    gl.uniform2f(u.uSize, this.W, this.H);
    gl.uniform4f(u.uWash, f.wash[0], f.wash[1], f.wash[2], f.washA);
    gl.uniform1f(u.uFade, f.fade);
    gl.uniform1f(u.uPulse, f.pulse);
    gl.uniform1f(u.uSat, f.sat);
    gl.uniform1f(u.uTime, f.time);
    gl.uniform1f(u.uMist, f.mist);
    gl.drawArrays(gl.TRIANGLES, 0, 3);
  }
}
