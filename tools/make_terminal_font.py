#!/usr/bin/env python3
"""Makes assets/fonts/glass_tty_filled.ttf, the menus' font, and its bold from Glass TTY VT220
(https://github.com/svofski/glasstty, public domain): needs fontTools and Pillow.

    tools/make_terminal_font.py Glass_TTY_VT220.ttf

The original draws the tube's scanlines into the glyphs, which shows as gaps at twice the
size. This redraws each 10x20 cell solid (the tube shader draws the lines) and adds the
characters the game writes that it lacks. Crisp at 20 px and its multiples only. The bold
is each character struck twice, a dot apart, as the terminal did it: the same cell, so it keeps
the grid."""
import sys
from fontTools.fontBuilder import FontBuilder
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.ttLib import TTFont
from PIL import Image, ImageDraw, ImageFont

W, H, ASCENT, PX = 10, 20, 16, 50
src = sys.argv[1]
face = ImageFont.truetype(src, H, layout_engine=ImageFont.Layout.BASIC)
have = {c for c in TTFont(src).getBestCmap() if 32 <= c < 127 or 160 < c < 0x2600}


def cell(code):
    im = Image.new("1", (W, H))
    d = ImageDraw.Draw(im)
    d.fontmode = "1"
    d.text((0, ASCENT), chr(code), font=face, fill=1, anchor="ls")
    on = {(x, y) for x in range(W) for y in range(H) if im.getpixel((x, y))}
    # The scanline gaps: every other row left out. Each drawn row fills the one under it.
    if not any((x, y + 1) in on for x, y in on):
        on |= {(x, y + 1) for x, y in on if y + 1 < H}
    return on


def rows(*lines):
    """A cell drawn from `y: pattern` rows, each two pixels tall as the font's own are."""
    return {(x, y + k) for y, line in lines for k in (0, 1) for x, c in enumerate(line) if c == "#"}


cells = {c: cell(c) for c in have}
cells[0x2019] = rows((2, "....##...."), (4, "....##...."), (6, "...##....."))
cells[0x2018] = rows((2, ".....##..."), (4, "....##...."), (6, "....##...."))
cells[0x201C] = rows((2, "..##..##.."), (4, ".##..##..."), (6, ".##..##..."))
cells[0x201D] = rows((2, "..##..##.."), (4, "..##..##.."), (6, ".##..##..."))
cells[0x2013] = rows((8, ".########."))
cells[0x2014] = rows((8, "##########"))
cells[0x2026] = rows((14, "##..##..##"))
cells[0x00B7] = rows((8, "....##...."), (10, "....##...."))
cells[0x2588] = {(x, y) for x in range(W) for y in range(H)}
# The company mark (ui/CompanyMark.gd): a slope up to the right, hatching, and a hatched slope down.
cells[0x25E2] = {(x, y) for x, y in cells[0x2588] if x >= W - 1 - y // 2}
cells[0xE000] = {(x, y) for x, y in cells[0x2588] if (x + y // 2) % 5 < 2}
cells[0xE001] = {(x, y) for x, y in cells[0x2588] if x == y // 2} | {(x, y) for x, y in cells[0xE000] if x < y // 2}

names = {c: "uni%04X" % c for c in sorted(cells)}


def save(path, style, drawn):
    glyphs, metrics = {}, {}
    for code, name in [(None, ".notdef"), *names.items()]:
        pen = TTGlyphPen(None)
        on = drawn[ord("?")] if code is None else drawn[code]
        for y in range(H):
            x = 0
            while x < W:
                if (x, y) not in on:
                    x += 1
                    continue
                end = x
                while (end, y) in on:
                    end += 1
                top, low = (ASCENT - y) * PX, (ASCENT - y - 1) * PX
                pen.moveTo((x * PX, low)); pen.lineTo((x * PX, top))
                pen.lineTo((end * PX, top)); pen.lineTo((end * PX, low)); pen.closePath()
                x = end
        glyphs[name] = pen.glyph()
        metrics[name] = (W * PX, 0)

    fb = FontBuilder(H * PX, isTTF=True)
    fb.setupGlyphOrder([".notdef", *names.values()])
    fb.setupCharacterMap(names)
    fb.setupGlyf(glyphs)
    fb.setupHorizontalMetrics({n: (w, glyphs[n].xMin if glyphs[n].numberOfContours else 0) for n, (w, _) in metrics.items()})
    fb.setupHorizontalHeader(ascent=ASCENT * PX, descent=-(H - ASCENT) * PX)
    fb.setupNameTable({"familyName": "Glass TTY Filled", "styleName": style})
    fb.setupOS2(sTypoAscender=ASCENT * PX, sTypoDescender=-(H - ASCENT) * PX, sTypoLineGap=0,
                usWinAscent=ASCENT * PX, usWinDescent=(H - ASCENT) * PX)
    fb.setupPost(isFixedPitch=1)
    fb.save(path)


save("assets/fonts/glass_tty_filled.ttf", "Regular", cells)
save("assets/fonts/glass_tty_filled_bold.ttf", "Bold",
     {c: on | {(x + 1, y) for x, y in on if x + 1 < W} for c, on in cells.items()})
print(len(cells), "characters")
