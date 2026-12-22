#!/usr/bin/env node
// Bakes Rook's surface (the Rook Surface Lab's "Maria + Basin"): soft basalt plains over pale
// highlands, two ray craters, the MALLOW's crash scar on the widest empty plain and a faint grit speckle.
// Writes an equirectangular map, assets/planets/rook_surface.png (x = longitude -PI..PI from
// atan2(x, z), y = latitude -PI/2 at the top, screen-down), and assets/planets/rook_surface.tres
// with the craters PlanetVisual's surface shader draws over it (their rims catch the light, so
// they can't be baked). The noise and rolls are the lab's, so the face matches it exactly.
//   node tools/bake_rook_surface.mjs
import { writeFileSync } from 'node:fs';
import { deflateSync } from 'node:zlib';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..');
const W = 1024, H = 512;
const B = [115, 107, 102], MARE = [70, 72, 78];

const mix = (a, b, t) => [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t];
const dark = (c, t) => [c[0] * (1 - t), c[1] * (1 - t), c[2] * (1 - t)];
const light = (c, t) => mix(c, [255, 255, 255], t);
const dot = (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
const norm = (a) => { const l = Math.hypot(a[0], a[1], a[2]) || 1; return [a[0] / l, a[1] / l, a[2] / l]; };
const cross = (a, b) => [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]];
const fromLL = (lon, lat) => [Math.cos(lat) * Math.sin(lon), Math.sin(lat), Math.cos(lat) * Math.cos(lon)];
function rng(seed) { let a = seed >>> 0; return () => { a = (a + 0x6D2B79F5) | 0; let t = Math.imul(a ^ (a >>> 15), 1 | a); t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t; return ((t ^ (t >>> 14)) >>> 0) / 4294967296; }; }
function h3(x, y, z) { const h = Math.sin(x * 127.1 + y * 311.7 + z * 74.7) * 43758.5453; return h - Math.floor(h); }
function vn(x, y, z) {
  const ix = Math.floor(x), iy = Math.floor(y), iz = Math.floor(z);
  const fx = x - ix, fy = y - iy, fz = z - iz;
  const ux = fx * fx * (3 - 2 * fx), uy = fy * fy * (3 - 2 * fy), uz = fz * fz * (3 - 2 * fz);
  const a = h3(ix, iy, iz), b = h3(ix + 1, iy, iz), c = h3(ix, iy + 1, iz), d = h3(ix + 1, iy + 1, iz);
  const e = h3(ix, iy, iz + 1), f = h3(ix + 1, iy, iz + 1), g = h3(ix, iy + 1, iz + 1), h = h3(ix + 1, iy + 1, iz + 1);
  const x1 = a + (b - a) * ux, x2 = c + (d - c) * ux, x3 = e + (f - e) * ux, x4 = g + (h - g) * ux;
  const y1 = x1 + (x2 - x1) * uy, y2 = x3 + (x4 - x3) * uy;
  return y1 + (y2 - y1) * uz;
}
function fbm(q, freq, oct, off) {
  let s = 0, a = 0.5, f = freq, n = 0;
  for (let i = 0; i < oct; i++) { s += a * vn(q[0] * f + off, q[1] * f + off * 1.7, q[2] * f - off); n += a; f *= 2; a *= 0.5; }
  return s / n;
}
const randUnit = (r) => fromLL(r() * Math.PI * 2, Math.asin(r() * 2 - 1));
function craters(seed, n, size) { const r = rng(seed); const out = []; for (let i = 0; i < n; i++) out.push({ c: randUnit(r), r: size(r) }); return out; }
function chain(seed, n, rad, step) {
  const r = rng(seed); const s = randUnit(r); const t = norm(cross(s, randUnit(r))); const out = [];
  for (let i = 0; i < n; i++) { const a = i * step; out.push({ c: norm([s[0] * Math.cos(a) + t[0] * Math.sin(a), s[1] * Math.cos(a) + t[1] * Math.sin(a), s[2] * Math.cos(a) + t[2] * Math.sin(a)]), r: rad * (0.7 + 0.6 * r()) }); }
  return out;
}
const ang = (q, c) => Math.acos(Math.max(-1, Math.min(1, dot(q, c))));
function tangentAngle(q, c) {
  let e1 = cross(c, [0, 1, 0]); if (Math.hypot(e1[0], e1[1], e1[2]) < 0.01) e1 = cross(c, [1, 0, 0]);
  e1 = norm(e1); const e2 = cross(c, e1); const d = dot(q, c);
  const v = [q[0] - c[0] * d, q[1] - c[1] * d, q[2] - c[2] * d];
  return Math.atan2(dot(v, e2), dot(v, e1));
}

const rays = [{ c: norm(fromLL(0.8, 0.35)), r: 0.07 }, { c: norm(fromLL(3.6, -0.5)), r: 0.05 }];
// The MALLOW's crash scar: she came in from the south, dug in and stopped nose north. MallowWreck.LON/LAT match `at`
const scar = { at: [2.34, 0.5], tail: -0.86, stop: 0.45, wide: 0.25 };
const smooth = (a, b, x) => { const t = Math.min(1, Math.max(0, (x - a) / (b - a))); return t * t * (3 - 2 * t); };
const scarUp = fromLL(scar.at[0], scar.at[1] - Math.PI / 2), scarEast = [Math.cos(scar.at[0]), 0, -Math.sin(scar.at[0])];
const scarMid = fromLL(...scar.at);

function crash(c, q) {
  if (dot(q, scarMid) < 0.1) return c;
  // n north and e east of the wreck, in radians over the ground
  const n = Math.atan2(dot(q, scarUp), dot(q, scarMid)), e = Math.asin(Math.max(-1, Math.min(1, dot(q, scarEast))));
  const rough = fbm(q, 9, 3, 21.7) - 0.5, fine = fbm(q, 26, 2, 4.1) - 0.5;
  const nose = n > 0.12 ? Math.sqrt(Math.max(0, 1 - Math.pow((n - 0.12) / (scar.stop - 0.12), 2))) : 1;
  const open = 0.1 + 0.9 * smooth(-0.62, -0.12, n);
  const half = scar.wide * open * nose * smooth(scar.tail, scar.tail + 0.2, n);
  const out = Math.hypot(Math.max(0, Math.abs(e) - half), Math.max(0, n - scar.stop), Math.max(0, scar.tail - n));
  const edge = (Math.abs(e) < half ? Math.abs(e) - half : out) + rough * 0.13 + fine * 0.05;
  if (edge > 0) {
    // Dirt thrown ahead and to the sides in uneven streaks, none back the way she came
    const a = Math.atan2(e, n + 0.12), side = Math.abs(a) / Math.PI;
    const k = Math.floor((a + Math.PI) * 11 + rough * 1.6), throwTo = (0.1 + 0.42 * Math.pow(h3(k, 7, 3), 2)) * (1 - smooth(0.5, 0.78, side));
    if (edge < 0.028) return light(c, 0.2 + fine * 0.5);
    if (edge < 0.07 && n > -0.6) return light(c, 0.1);
    if (edge < throwTo && fine > -0.14 + 0.3 * edge / throwTo) return light(c, 0.15 * (1 - edge / throwTo) + 0.03);
    return edge < 0.55 && h3(Math.floor(q[0] * 48), Math.floor(q[1] * 48), Math.floor(q[2] * 48)) > 0.985 && side < 0.6 ? dark(c, 0.2) : c;
  }
  if (edge > -0.03) return dark(c, 0.2);
  // Scorched floor, combed along the way she slid
  const comb = fbm([e * 5, n * 0.9, 0.3], 7, 2, 12.9) - 0.5;
  return dark(mix(B, MARE, 0.35), 0.1 + (edge < -0.11 ? 0.07 : 0) + (comb > 0.05 ? 0.07 : comb < -0.09 ? -0.06 : 0));
}
const CRATERS = craters(3, 14, (r) => 0.04 + Math.pow(r(), 2) * 0.12).concat(rays, chain(9, 6, 0.018, 0.07));

function surface(q) {
  let c = fbm(q, 1.4, 4, 7.3) > 0.56 ? mix(B, MARE, 0.3) : light(B, 0.03);
  for (let i = 0; i < rays.length; i++) {
    const R = rays[i], d = ang(q, R.c);
    if (d < R.r * 1.7) c = light(c, 0.14);
    else if (d < R.r * 6) { const fade = 1 - (d - R.r) / (R.r * 5); const f = (tangentAngle(q, R.c) / (Math.PI * 2) * 11 + h3(i, 3, 9) + 1) % 1; if (Math.abs(f - 0.5) < 0.09 * fade + 0.01) c = light(c, 0.22 * fade); }
  }
  c = crash(c, q);
  const s = h3(Math.floor(q[0] * 70), Math.floor(q[1] * 70), Math.floor(q[2] * 70));
  if (s > 0.95) c = light(c, 0.06); else if (s < 0.05) c = dark(c, 0.08);
  return c;
}

// --- PNG ---------------------------------------------------------------------------------
const raw = Buffer.alloc((W * 3 + 1) * H);
for (let j = 0; j < H; j++) {
  raw[j * (W * 3 + 1)] = 0;
  for (let i = 0; i < W; i++) {
    const c = surface(fromLL((i + 0.5) / W * Math.PI * 2 - Math.PI, (j + 0.5) / H * Math.PI - Math.PI / 2));
    const o = j * (W * 3 + 1) + 1 + i * 3;
    raw[o] = Math.round(c[0]); raw[o + 1] = Math.round(c[1]); raw[o + 2] = Math.round(c[2]);
  }
}
const CRC = []; for (let n = 0; n < 256; n++) { let c = n; for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1; CRC[n] = c >>> 0; }
const crc = (buf) => { let c = 0xffffffff; for (const x of buf) c = CRC[(c ^ x) & 255] ^ (c >>> 8); return (c ^ 0xffffffff) >>> 0; };
const chunk = (type, data) => { const len = Buffer.alloc(4); len.writeUInt32BE(data.length); const td = Buffer.concat([Buffer.from(type), data]); const c = Buffer.alloc(4); c.writeUInt32BE(crc(td)); return Buffer.concat([len, td, c]); };
const ihdr = Buffer.alloc(13); ihdr.writeUInt32BE(W, 0); ihdr.writeUInt32BE(H, 4); ihdr[8] = 8; ihdr[9] = 2;
writeFileSync(join(ROOT, 'assets/planets/rook_surface.png'), Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk('IHDR', ihdr), chunk('IDAT', deflateSync(raw, { level: 9 })), chunk('IEND', Buffer.alloc(0))]));

// --- Resource ----------------------------------------------------------------------------
const f = (x) => Number(x.toFixed(5));
const list = CRATERS.map((k) => `${f(k.c[0])}, ${f(k.c[1])}, ${f(k.c[2])}, ${f(k.r)}`).join(', ');
writeFileSync(join(ROOT, 'assets/planets/rook_surface.tres'), `[gd_resource type="Resource" script_class="PlanetSurface" load_steps=3 format=3]

[ext_resource type="Script" path="res://entities/Planet/PlanetSurface.gd" id="1_surface"]
[ext_resource type="Texture2D" path="res://assets/planets/rook_surface.png" id="2_map"]

[resource]
script = ExtResource("1_surface")
map = ExtResource("2_map")
craters = PackedVector4Array(${list})
`);
console.log(`rook_surface.png ${W}x${H}, ${CRATERS.length} craters`);
