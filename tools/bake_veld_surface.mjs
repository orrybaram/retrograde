#!/usr/bin/env node
// Bakes Veld's surface (the Veld Look Lab's "The whole wind") into assets/planets/veld_surface.png
// and .tres. Map layout as in bake_rook_surface.mjs; alpha is blown dust (1 none, 2/3 thin, 1/3 thick).
//   node tools/bake_veld_surface.mjs
import { writeFileSync } from 'node:fs';
import { crc32, deflateSync } from 'node:zlib';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..');
const B = [172, 102, 64], DEEP = [122, 68, 48], FROST = [200, 170, 146], SNOW = [216, 198, 180], ICE = [124, 142, 152], CRACK = [84, 46, 36];
const MW = 1536, MH = 768, TAU = Math.PI * 2;
function mix(a, b, t) { return [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t]; }
function dark(c, t) { return [c[0] * (1 - t), c[1] * (1 - t), c[2] * (1 - t)]; }
function light(c, t) { return mix(c, [255, 255, 255], t); }
function dot(a, b) { return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]; }
function norm(a) { const l = Math.hypot(a[0], a[1], a[2]) || 1; return [a[0] / l, a[1] / l, a[2] / l]; }
function cross(a, b) { return [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]]; }
function fromLL(lon, lat) { return [Math.cos(lat) * Math.sin(lon), Math.sin(lat), Math.cos(lat) * Math.cos(lon)]; }
function rng(seed) { let a = seed >>> 0; return () => { a = (a + 0x6D2B79F5) | 0; let t = Math.imul(a ^ (a >>> 15), 1 | a); t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t; return ((t ^ (t >>> 14)) >>> 0) / 4294967296; }; }
function h3(x, y, z) { let h = Math.imul(x | 0, 374761393) ^ Math.imul(y | 0, 668265263) ^ Math.imul(z | 0, 1440662683); h = Math.imul(h ^ (h >>> 13), 1274126177); return ((h ^ (h >>> 16)) >>> 0) / 4294967296; }
function vn(x, y, z) {
  const ix = Math.floor(x), iy = Math.floor(y), iz = Math.floor(z), fx = x - ix, fy = y - iy, fz = z - iz;
  const ux = fx * fx * (3 - 2 * fx), uy = fy * fy * (3 - 2 * fy), uz = fz * fz * (3 - 2 * fz);
  const l = (a, b, t) => a + (b - a) * t, p = (j, k) => l(h3(ix, iy + j, iz + k), h3(ix + 1, iy + j, iz + k), ux);
  return l(l(p(0, 0), p(1, 0), uy), l(p(0, 1), p(1, 1), uy), uz);
}
function fbm(q, freq, oct, off) {
  let s = 0, a = 0.5, f = freq, n = 0;
  for (let i = 0; i < oct; i++) { s += a * vn(q[0] * f + off, q[1] * f + off * 1.7, q[2] * f - off); n += a; f *= 2; a *= 0.5; }
  return s / n;
}
// The wind falls off the cap at the pole (y = -1) and bends as it goes: th is the way down
// from the pole, psi the streamline a point lies on.
function wind(q, swirl) { const th = Math.acos(Math.max(-1, Math.min(1, -q[1]))); return { th, psi: Math.atan2(q[0], q[2]) - swirl * Math.log(th + 0.25) }; }
function streak(w, f, along, off) { return 0.65 * vn(Math.cos(w.psi) * f + off, Math.sin(w.psi) * f - off, w.th * along + off) + 0.35 * vn(Math.cos(w.psi) * f * 2.3 - off, Math.sin(w.psi) * f * 2.3, w.th * along * 1.7); }
const SWIRL = 1.5;
function pits(seed, n, size, lo, hi) { const r = rng(seed), out = []; for (let i = 0; i < n; i++) { const y = -Math.cos(lo + (hi - lo) * Math.sqrt((i + r()) / n)); out.push({ c: fromLL(r() * TAU, Math.asin(y)), r: size(r) }); } for (const k of out) k.w = wind(k.c, SWIRL); return out; }
// A pale drift in the lee of every crater: 1 at the rim, 0 at the tip
function lee(q, w, ks, len) {
  let best = 0;
  for (const k of ks) {
    const a = w.th - k.w.th, L = k.r * len; if (a < 0 || a > L) continue;
    let d = w.psi - k.w.psi; d -= Math.round(d / TAU) * TAU;
    const t = a / L, across = Math.abs(d * Math.sin(w.th));
    if (across < k.r * 0.95 * (1 - t) * (0.75 + 0.5 * vn(w.psi * 40, a * 30, 3))) best = Math.max(best, 1 - t);
  }
  return best;
}
const lines = (() => { const r = rng(23), out = []; for (let i = 0; i < 9; i++) { const n = norm([r() - 0.5, r() - 0.5, r() - 0.5]); const a = norm(cross(n, [r() - 0.5, r() - 0.5, r() - 0.5])); out.push({ n, a, ext: 0.6 + r() * 0.9, w: 0.006 + 0.012 * r() }); } return out; })();
function crack(q, k) { let m = 9; for (const g of lines) { if (dot(q, g.a) < Math.cos(g.ext)) continue; const d = Math.abs(dot(q, g.n) + (fbm(q, 5, 3, 4) - 0.5) * 0.22); m = Math.min(m, d / (g.w * k)); } return m; }
function ground(q) { const g = h3(Math.floor(q[0] * 80), Math.floor(q[1] * 80), Math.floor(q[2] * 80)), c = plain(q); return g > 0.95 ? light(c, 0.06) : g < 0.05 ? dark(c, 0.08) : c; }
function plain(q) { const n = fbm(q, 1.5, 4, 5.2); return n > 0.57 ? mix(B, DEEP, 0.6) : n > 0.52 ? mix(B, DEEP, 0.3) : n < 0.4 ? light(B, 0.07) : B; }
function cap(q, w, size, c) {
  const rough = fbm(q, 4.5, 5, 9), edge = size * (0.5 + rough), d = w.th / edge;
  if (d > 1) { // outliers: frost left behind past the edge
    if (d < 1.5 && fbm(q, 9, 3, 21) > 0.6 + (d - 1) * 0.16) return mix(c, FROST, 0.75);
    return d < 1.08 ? mix(c, DEEP, 0.45) : c;
  }
  const wob = fbm(q, 5, 4, 2), twist = Math.atan2(q[0], q[2]) - 7.5 * Math.pow(w.th, 0.8) / size * 0.62;
  const arm = (((twist * 4 + wob * 7) / TAU) % 1 + 1) % 1, gap = fbm(q, 6, 3, 14);
  const wide = 0.3 * Math.min(1, w.th / (size * 0.3)) * Math.max(0, Math.min(1, (gap - 0.36) * 5));
  if (arm < wide) return arm < wide * 0.5 ? mix(B, DEEP, 0.3) : mix(B, FROST, 0.5);
  if (d > 0.86) return mix(B, FROST, 0.8);
  return fbm(q, 7, 3, 6) > 0.53 ? SNOW : mix(FROST, SNOW, 0.45);
}
function streaks(q, w, c, k) {
  const s = streak(w, 10, 3.2, 3.1), where = fbm(q, 2, 3, 27);
  if (s + where * 0.5 > 0.97) return mix(c, FROST, 0.5 * k); if (s + where * 0.5 > 0.9) return mix(c, FROST, 0.22 * k);
  if (s - where * 0.5 < 0.04) return mix(c, DEEP, 0.6 * k); if (s - where * 0.5 < 0.1) return mix(c, DEEP, 0.3 * k);
  return c;
}
function windows(q, w, c, at) {
  const n = 0.6 * fbm(q, 2.1, 3, 12.5) + 0.4 * streak(w, 4, 1.2, 8);
  if (n < at) return n > at - 0.018 ? mix(c, FROST, 0.5) : c;
  const v = Math.abs(fbm(q, 7, 3, 1.3) - 0.5);
  return v < 0.012 ? light(ICE, 0.35) : n > at + 0.06 ? dark(ICE, 0.16) : ICE;
}
const few = pits(41, 24, (r) => 0.028 + Math.pow(r(), 2.2) * 0.1, 0.62, 2.8);
const TILT = 0.95;

function surface(q, w) {
  let c = windows(q, w, streaks(q, w, ground(q), 0.8), 0.6);
  if (crack(q, 0.6) < 1 && w.th > 0.7) c = mix(c, CRACK, 0.6);
  const l = lee(q, w, few, 8);
  if (l > 0) c = mix(c, FROST, l > 0.5 ? 0.7 : 0.4);
  return cap(q, w, 0.56, c);
}
function dust(q) {
  const s = streak(wind(q, 2.1), 3.2, 1.1, 17) * 0.7 + fbm(q, 3, 3, 31) * 0.3;
  return s > 0.6 ? 2 : s > 0.54 ? 1 : 0;
}

const ROW = MW * 4 + 1, raw = Buffer.alloc(ROW * MH);
for (let j = 0; j < MH; j++) for (let i = 0; i < MW; i++) {
  const q = fromLL((i + 0.5) / MW * TAU - Math.PI, (j + 0.5) / MH * Math.PI - Math.PI / 2), o = j * ROW + 1 + i * 4;
  surface(q, wind(q, SWIRL)).forEach((v, k) => { raw[o + k] = Math.round(v); });
  raw[o + 3] = 255 - 85 * dust(q);
}
const chunk = (type, data) => {
  const td = Buffer.concat([Buffer.from(type), data]), len = Buffer.alloc(4), crc = Buffer.alloc(4);
  len.writeUInt32BE(data.length); crc.writeUInt32BE(crc32(td));
  return Buffer.concat([len, td, crc]);
};
const ihdr = Buffer.alloc(13); ihdr.writeUInt32BE(MW, 0); ihdr.writeUInt32BE(MH, 4); ihdr[8] = 8; ihdr[9] = 6;
writeFileSync(join(ROOT, 'assets/planets/veld_surface.png'), Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk('IHDR', ihdr), chunk('IDAT', deflateSync(raw, { level: 9 })), chunk('IEND', Buffer.alloc(0))]));

const f = (x) => Number(x.toFixed(5));
const list = few.map((k) => `${f(k.c[0])}, ${f(k.c[1])}, ${f(k.c[2])}, ${f(k.r)}`).join(', ');
writeFileSync(join(ROOT, 'assets/planets/veld_surface.tres'), `[gd_resource type="Resource" script_class="PlanetSurface" load_steps=3 format=3]

[ext_resource type="Script" path="res://entities/Planet/PlanetSurface.gd" id="1_surface"]
[ext_resource type="Texture2D" path="res://assets/planets/veld_surface.png" id="2_map"]

[resource]
script = ExtResource("1_surface")
map = ExtResource("2_map")
craters = PackedVector4Array(${list})
tilt = 0.95
dust = 0.13
`);
console.log(`veld_surface.png ${MW}x${MH}, ${few.length} craters`);
