#!/usr/bin/env node
// Bakes stone 2's rock (the Asteroid Look Lab's "Deep bite") in Rook's colours.
// Atlas, top to bottom: albedo, macro slope (RG), detail direction (RG) + kind (B).
// Light-dependent parts are left to entities/structures/Asteroid.gdshader.
//   node tools/bake_asteroid.mjs
import { writeFileSync } from 'node:fs';
import { deflateSync } from 'node:zlib';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..');
const RADIUS = 175, TEXEL = 2, R = RADIUS / TEXEL, W = 272, SEED = 1;
const SEAT = (305.27 - 180 + 28) * Math.PI / 180; // GateRock.sunk_direction()
const B = [115, 107, 102], MARE = [70, 72, 78];
const RIM = 1, BOULDER = 2, EDGE = 3; // Asteroid.gdshader's kinds

const mix = (a, b, t) => a.map((v, i) => v + (b[i] - v) * t);
const dark = (c, t) => mix(c, [0, 0, 0], t), light = (c, t) => mix(c, [255, 255, 255], t);
const rng = (seed) => { let a = seed >>> 0; return () => { a = (a + 0x6D2B79F5) | 0; let t = Math.imul(a ^ (a >>> 15), 1 | a); t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t; return ((t ^ (t >>> 14)) >>> 0) / 4294967296; }; };
const h3 = (x, y, z) => { const h = Math.sin(x * 127.1 + y * 311.7 + z * 74.7) * 43758.5453; return h - Math.floor(h); };
const vn = (x, y, z) => {
  const i = Math.floor(x), j = Math.floor(y), k = Math.floor(z), s = (t) => t * t * (3 - 2 * t), l = (a, b, t) => a + (b - a) * t;
  const u = s(x - i), v = s(y - j), w = s(z - k);
  const face = (q) => l(l(h3(i, j, q), h3(i + 1, j, q), u), l(h3(i, j + 1, q), h3(i + 1, j + 1, q), u), v);
  return l(face(k), face(k + 1), w);
};
const fbm = (x, y, z, f, oct, off) => { let s = 0, a = 0.5, n = 0; for (let i = 0; i < oct; i++) { s += a * vn(x * f + off, y * f + off * 1.7, z * f - off); n += a; f *= 2; a *= 0.5; } return s / n; };
const smin = (a, b, k) => { const h = Math.max(k - Math.abs(a - b), 0) / k; return Math.min(a, b) - h * h * k * 0.25; };
const smax = (a, b, k) => -smin(-a, -b, k);

function shape() {
  const r = rng(SEED * 7919 + 13), j = (a) => (r() * 2 - 1) * a, side = -1;
  const a = j(0.4) - 0.35, c = Math.cos(a), n = Math.sin(a), d = 0.46 + j(0.05);
  const s = { craters: [] };
  s.lobes = [[-c * d, -n * d, 0.74 + j(0.04)], [c * (d + 0.1), n * (d + 0.1), 0.5 + j(0.06)]];
  s.bites = [[0.2 * c - side * n * 0.98, 0.2 * n + side * c * 0.98, 0.62], [-c * 1.22 + side * n * 0.5, -n * 1.22 - side * c * 0.5, 0.3]];
  for (let i = 0; i < 4; i++) { const t = r() * 6.283, q = Math.sqrt(r()) * 0.82; s.craters.push([Math.cos(t) * q, Math.sin(t) * q, 0.04 + r() * r() * 0.14]); }
  return s;
}
const s = shape();
function field(x, y) {
  let d = 9;
  for (const l of s.lobes) d = smin(d, Math.hypot(x - l[0], y - l[1]) - l[2], 0.6);
  for (const b of s.bites) d = smax(d, b[2] - Math.hypot(x - b[0], y - b[1]), 0.12);
  const t = Math.min(1, Math.max(0, -d / 0.62));
  return { e: d + (fbm(x, y, 0, 2.6, 3, SEED * 3.1 + 5) - 0.5) * 2 * 0.08, z: 0.62 * Math.sqrt(t * (2 - t)) };
}

const o = W / 2, P = 1 / R, g = Math.max(1, Math.round(R * 0.02)), off = SEED * 2.3 + 7.3;
const at = (i) => (i + 0.5 - o) * P;
const f = Array.from({ length: W * W }, (_, k) => field(at(k % W), at(Math.floor(k / W))));
const col = new Array(W * W), slope = new Array(W * W), detail = new Array(W * W);
const mare = mix(B, MARE, 0.3), pale = light(B, 0.03);
for (let j = g; j < W - g; j++) for (let i = g; i < W - g; i++) {
  const k = j * W + i;
  if (f[k].e >= 0) continue;
  const x = at(i), y = at(j), z = f[k].z;
  slope[k] = [(f[k - g].z - f[k + g].z) / (2 * g * P), (f[k - g * W].z - f[k + g * W].z) / (2 * g * P)];
  let c = fbm(x, y, z, 1.5, 4, off) > 0.56 ? mare : pale;
  for (const b of s.bites) { const d = Math.hypot(x - b[0], y - b[1]) / b[2] + (fbm(x, y, z, 5, 2, off) - 0.5) * 0.1; if (d < 1.3) c = mare; else if (d < 1.39) c = light(B, 0.2); }
  for (const q of s.craters) {
    const dx = x - q[0], dy = y - q[1], d = Math.hypot(dx, dy, (z - field(q[0], q[1]).z) * 0.9);
    if (d >= q[2]) continue;
    if (d > q[2] - Math.max(0.02, 1.3 * P)) { const l = Math.hypot(dx, dy) || 1; detail[k] = [dx / l, dy / l, RIM]; } else c = dark(c, 0.27);
  }
  const t = h3(Math.floor(x * 70), Math.floor(y * 70), Math.floor(z * 70) + SEED);
  if (t > 0.95) c = light(c, 0.06); else if (t < 0.05) c = dark(c, 0.08);
  col[k] = c;
}

const r = rng(SEED * 101 + 7);
for (let m = 0, tries = 0; m < 22 && tries < 264; tries++) {
  const a = r() * 6.283, d = Math.sqrt(r()) * 1.25, x = Math.cos(a) * d, y = Math.sin(a) * d, size = 0.02 + r() ** 3 * 0.03, sd = r() * 99;
  if (field(x, y).e > 0.015) continue;
  if (m % 2 === 0 && Math.hypot(x - s.bites[0][0], y - s.bites[0][1]) > s.bites[0][2] * 1.7) continue;
  m++;
  const cx = x * R + o, cy = y * R + o, q = Math.max(size * R, 0.9), home = slope[Math.floor(cy) * W + Math.floor(cx)] ?? [0, 0];
  for (let j = Math.floor(cy - q * 1.3); j <= cy + q * 1.3; j++) for (let i = Math.floor(cx - q * 1.3); i <= cx + q * 1.3; i++) {
    const dx = i + 0.5 - cx, dy = j + 0.5 - cy, t = Math.atan2(dy, dx);
    if (Math.hypot(dx, dy) >= q * (0.78 + 0.4 * vn(Math.cos(t) * 1.6 + sd, Math.sin(t) * 1.6, 0))) continue;
    const k = j * W + i;
    col[k] = B; slope[k] = home; detail[k] = [dx / q / 1.3, dy / q / 1.3, BOULDER];
  }
}

// Cracks and a dull bruise where the stone is jammed in.
let edge = 1.6;
const ux = Math.cos(SEAT), uy = Math.sin(SEAT);
while (edge > 0 && field(ux * edge, uy * edge).e >= 0) edge -= 0.01;
const e = edge * R, rr = rng(55), cracked = new Set();
for (let m = 0; m < 5; m++) {
  let t = SEAT + Math.PI + (m - 2) * 0.42 + (rr() - 0.5) * 0.2;
  let x = o + ux * (e - R * 0.02) + uy * (m - 2) * R * 0.1, y = o + uy * (e - R * 0.02) - ux * (m - 2) * R * 0.1;
  const len = R * (0.22 + rr() * 0.3) * (m === 2 ? 1.3 : 1);
  for (let q = 0; q < len; q += 0.5) {
    if (q % 6 < 0.5) t += (rr() - 0.5) * 0.8;
    x += Math.cos(t) * 0.5; y += Math.sin(t) * 0.5;
    const k = Math.floor(y) * W + Math.floor(x);
    cracked.add(k); if (q < len * 0.35) cracked.add(k + 1);
  }
}
for (const k of cracked) if (col[k]) { col[k] = dark(col[k], 0.5); detail[k] = undefined; }
for (let k = 0; k < W * W; k++) {
  if (!col[k]) continue;
  const i = k % W, j = Math.floor(k / W), dx = i + 0.5 - o - ux * e, dy = j + 0.5 - o - uy * e;
  const d = Math.hypot((dx * ux + dy * uy) / 0.17, (-dx * uy + dy * ux) / 0.3) / R + (vn(i * 0.18, j * 0.18, 3) - 0.5) * 0.35;
  if (d < 1) col[k] = dark(col[k], 0.2 * (1 - d) + 0.06);
}
for (let k = 0; k < W * W; k++) {
  if (!col[k] || detail[k]?.[2] === BOULDER || (col[k - 1] && col[k + 1] && col[k - W] && col[k + W])) continue;
  const x = k % W - o, y = Math.floor(k / W) - o, l = Math.hypot(x, y);
  detail[k] = [x / l, y / l, EDGE];
}

// Collision outline: walk the edge's unit segments into a loop, then thin it.
const inside = (i, j) => i >= 0 && j >= 0 && i < W && j < W && f[j * W + i].e < 0;
const next = new Map(), key = (x, y) => y * (W + 1) + x;
for (let j = 0; j < W; j++) for (let i = 0; i < W; i++) {
  if (!inside(i, j)) continue;
  if (!inside(i, j - 1)) next.set(key(i, j), key(i + 1, j));
  if (!inside(i + 1, j)) next.set(key(i + 1, j), key(i + 1, j + 1));
  if (!inside(i, j + 1)) next.set(key(i + 1, j + 1), key(i, j + 1));
  if (!inside(i - 1, j)) next.set(key(i, j + 1), key(i, j));
}
const loop = [], start = next.keys().next().value;
for (let k = start; ;) { loop.push([k % (W + 1), Math.floor(k / (W + 1))]); k = next.get(k); if (k === start) break; }
if (loop.length !== next.size) throw new Error('the rock is in more than one piece');
function thin(pts, tol) {
  const [a, b] = [pts[0], pts.at(-1)], l = Math.hypot(b[0] - a[0], b[1] - a[1]) || 1;
  let far = 0, n = 0;
  pts.forEach((p, i) => { const d = Math.abs((b[0] - a[0]) * (a[1] - p[1]) - (a[0] - p[0]) * (b[1] - a[1])) / l; if (d > far) { far = d; n = i; } });
  return far <= tol ? [a, b] : [...thin(pts.slice(0, n + 1), tol).slice(0, -1), ...thin(pts.slice(n), tol)];
}
const half = loop.length >> 1;
const outline = [...thin(loop.slice(0, half + 1), 1.2).slice(0, -1), ...thin([...loop.slice(half), loop[0]], 1.2).slice(0, -1)];

const H = W * 3, raw = Buffer.alloc((W * 4 + 1) * H);
const put = (page, k, c) => { const at2 = (page * W + Math.floor(k / W)) * (W * 4 + 1) + 1 + (k % W) * 4; for (let n = 0; n < 4; n++) raw[at2 + n] = Math.max(0, Math.min(255, Math.round(c[n]))); };
const signed = (v, span) => (Math.max(-1, Math.min(1, v / span)) + 1) * 127.5;
for (let k = 0; k < W * W; k++) {
  if (col[k]) put(0, k, [...col[k], 255]);
  put(1, k, [signed(slope[k]?.[0] ?? 0, 4), signed(slope[k]?.[1] ?? 0, 4), 0, 255]);
  put(2, k, detail[k] ? [signed(detail[k][0], 1), signed(detail[k][1], 1), detail[k][2] * 60, 255] : [127.5, 127.5, 0, 255]);
}
const CRC = []; for (let n = 0; n < 256; n++) { let c = n; for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1; CRC[n] = c >>> 0; }
const crc = (buf) => { let c = 0xffffffff; for (const x of buf) c = CRC[(c ^ x) & 255] ^ (c >>> 8); return (c ^ 0xffffffff) >>> 0; };
const chunk = (type, data) => { const len = Buffer.alloc(4); len.writeUInt32BE(data.length); const td = Buffer.concat([Buffer.from(type), data]); const c = Buffer.alloc(4); c.writeUInt32BE(crc(td)); return Buffer.concat([len, td, c]); };
const ihdr = Buffer.alloc(13); ihdr.writeUInt32BE(W, 0); ihdr.writeUInt32BE(H, 4); ihdr[8] = 8; ihdr[9] = 6;
writeFileSync(join(ROOT, 'assets/asteroids/deep_bite.png'), Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk('IHDR', ihdr), chunk('IDAT', deflateSync(raw, { level: 9 })), chunk('IEND', Buffer.alloc(0))]));
writeFileSync(join(ROOT, 'assets/asteroids/deep_bite.tres'), `[gd_resource type="Resource" script_class="AsteroidArt" load_steps=3 format=3]

[ext_resource type="Script" path="res://entities/structures/AsteroidArt.gd" id="1_art"]
[ext_resource type="Texture2D" path="res://assets/asteroids/deep_bite.png" id="2_atlas"]

[resource]
script = ExtResource("1_art")
atlas = ExtResource("2_atlas")
size = ${W * TEXEL}.0
outline = PackedVector2Array(${outline.map((p) => p.map((v) => (v - o) * TEXEL).join(', ')).join(', ')})
`);
console.log(`deep_bite ${W}x${H}, ${outline.length} outline points, seat edge ${(edge * RADIUS).toFixed(0)}`);
