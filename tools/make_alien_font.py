#!/usr/bin/env python3
"""Draws assets/fonts/alien_placeholder.png + .fnt: a stand-in script for the robot. Each
printable ASCII character gets its own made-up glyph, mirrored left to right, 9x11 px."""
import random, struct, zlib
W, H, COLS = 9, 11, 16
chars = [c for c in range(33, 127)]
rows = (len(chars) + COLS - 1) // COLS
img = [[0] * (COLS * W) for _ in range(rows * H)]
out = []
seen = set()
for i, c in enumerate(chars):
    key = ord(chr(c).lower())
    seed = key
    while True:
        rng = random.Random(seed * 7919 + 13)
        px = set()
        for _ in range(rng.choice([2, 3, 3])):
            x, y = rng.randrange(4), rng.randrange(8)
            for _ in range(rng.choice([2, 3])):
                dx, dy = rng.choice([(0, 1), (1, 0), (0, 1), (1, 1)])
                for _ in range(2):
                    px.add((x, y))
                    x, y = max(0, min(3, x + dx)), max(0, min(8, y + dy))
        px |= {(6 - x, y) for x, y in px}
        if len(px) >= 8:
            break
        seed += 1000
    ox, oy = (i % COLS) * W, (i // COLS) * H
    for x, y in px:
        img[oy + y + 1][ox + x + 1] = 255
    out.append(f"char id={c} x={ox} y={oy} width={W} height={H} xoffset=0 yoffset=1 xadvance={W} page=0 chnl=15")
out.append(f"char id=32 x=0 y=0 width=0 height=0 xoffset=0 yoffset=0 xadvance={W - 2} page=0 chnl=15")
raw = b"".join(b"\0" + b"".join(bytes((255, 255, 255, v)) for v in r) for r in img)
def chunk(t, d):
    return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d))
w, h = COLS * W, rows * H
open("assets/fonts/alien_placeholder.png", "wb").write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(raw)) + chunk(b"IEND", b""))
open("assets/fonts/alien_placeholder.fnt", "w").write("\n".join([
    'info face="AlienPlaceholder" size=12 bold=0 italic=0 charset="" unicode=1 stretchH=100 smooth=0 aa=1 padding=0,0,0,0 spacing=0,0',
    f"common lineHeight=14 base=11 scaleW={w} scaleH={h} pages=1 packed=0",
    'page id=0 file="alien_placeholder.png"', f"chars count={len(out)}"] + out) + "\n")
