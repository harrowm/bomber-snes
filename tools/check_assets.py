#!/usr/bin/env python3
"""Checks the generated assets against the art by decoding them again from the .inc files, independently of the generator:
every sprite frame, rebuilt from its entries and the sheet's tiles, must equal the picture in sprite_art.py; every ground tile
must be what its heights say; the logo's map must rebuild the logo. Writes a preview of every frame to build/sprites_preview.ppm.
Exit 1 with a message on the first difference."""
import os
import re
import sys

here = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, here)
import sprite_art as art
import gen_assets as gen

ROOT = os.path.dirname(here)
A = os.path.join(ROOT, "src/snes/assets")


def read(name):
    return open(os.path.join(A, name)).read()


def consts(text):
    return {m.group(1): int(m.group(2)) for m in re.finditer(r"^(\w+) = (-?\d+)\s*$", text, re.M)}


def section(text, label):
    """The lines after `label:` up to the next label."""
    lines, out, on = text.split("\n"), [], False
    for l in lines:
        if re.match(rf"^{label}:", l):
            on = True
            continue
        if on and re.match(r"^\w+:", l):
            break
        if on:
            out.append(l)
    return out


def numbers(lines, kw):
    out = []
    for l in lines:
        m = re.match(rf"\s*{kw} (.*?)(;.*)?$", l)
        if m:
            for v in m.group(1).split(","):
                v = v.strip()
                out.append(int(v[1:], 16) if v.startswith("$") else int(v))
    return out


def untile(data):
    """32 bytes of planes -> 8 rows of 8 indices."""
    rows = []
    for r in range(8):
        row = []
        for x in range(8):
            v = 0
            for plane in range(4):
                base = (plane // 2) * 16 + r * 2 + plane % 2
                v |= ((data[base] >> (7 - x)) & 1) << plane
            row.append(v)
        rows.append(row)
    return rows


def fail(msg):
    print("check_assets:", msg)
    sys.exit(1)


def main():
    text = read("sprites.inc")
    c = consts(text)
    sheet = numbers(section(text, "SpriteSheet"), "byte")
    assert len(sheet) == c["SHEET_BYTES"], (len(sheet), c["SHEET_BYTES"])
    tile = lambda n: untile(sheet[n * 32:(n + 1) * 32])
    frames_at = [m.group(1) for m in re.finditer(r"word Spr_(\w+) & \$FFFF", text)]
    assert len(frames_at) == c["SPR_COUNT"]
    preview, previews = [], 0
    k = 0
    for name, group in art.ALL:
        up = name.upper()
        if c[f"SPR_{up}"] != k or c[f"SPR_{up}_FRAMES"] != len(group):
            fail(f"{name}: frame numbering")
        for fi, rows in enumerate(group):
            lines = section(text, f"Spr_{frames_at[k]}")
            w = numbers(lines, "word")
            count, ent = w[0], w[1:]
            if len(ent) != count * 3:
                fail(f"{name} {fi}: {len(ent)} words for {count} entries")
            want = gen.pixels(rows)
            H, W = len(want), len(want[0])
            got = [[0] * (W + 32) for _ in range(H + 32)]
            for e in range(count):
                dx, dy, t = ent[e * 3:e * 3 + 3]
                large = bool(t & 512)
                t &= 511
                size = 32 if large else 16
                for ty in range(size // 8):
                    for tx in range(size // 8):
                        px = tile(t + ty * 16 + tx)
                        for r in range(8):
                            for x in range(8):
                                yy, xx = dy + ty * 8 + r, dx + tx * 8 + x
                                if px[r][x]:
                                    if got[yy][xx]:
                                        fail(f"{name} {fi}: two sprites on pixel {xx},{yy}")
                                    got[yy][xx] = px[r][x]
            for y in range(H):
                for x in range(W):
                    if got[y][x] != want[y][x]:
                        fail(f"{name} {fi}: pixel {x},{y} is {got[y][x]}, the art has {want[y][x]}")
            for y in range(H, H + 32):
                if any(got[y]):
                    fail(f"{name} {fi}: ink below the picture")
            preview.append((name, got, W, H))
            k += 1
    # the ground: every height pair gives the tile the surface says
    g = read("ground.inc")
    gc = consts(g)
    gt = numbers(section(g, "GroundTiles"), "byte")
    gi = numbers(section(g, "GroundIndex"), "word")
    n = gc["GROUND_N"]
    if len(gi) != n * n:
        fail("ground index size")
    for ai, a in enumerate(range(gc["GROUND_LO"], gc["GROUND_HI"] + 1, 2)):
        for bi, b in enumerate(range(gc["GROUND_LO"], gc["GROUND_HI"] + 1, 2)):
            t = gi[ai * n + bi]
            if untile(gt[t * 32:t * 32 + 32]) != [list(r) for r in gen.ground_tile(a, b)]:
                fail(f"ground tile for {a},{b}")
    if untile(gt[:32]) != [[0] * 8] * 8:
        fail("ground tile 0 must be sky")
    # the logo
    lg = read("logo.inc")
    lc = consts(lg)
    lt = numbers(section(lg, "LogoTiles"), "byte")
    lm = numbers(section(lg, "LogoMap"), "word")
    want = gen.pixels(gen.logo())
    for ty in range(lc["LOGO_H"]):
        for tx in range(lc["LOGO_W"]):
            v = lm[ty * lc["LOGO_W"] + tx]
            if v >> 10 != 5:
                fail("logo palette")
            t = (v & 0x3FF) - gc["GROUND_TILES"]
            px = untile(lt[t * 32:t * 32 + 32])
            for r in range(8):
                for x in range(8):
                    y2, x2 = ty * 8 + r, tx * 8 + x
                    exp = want[y2][x2] if y2 < len(want) and x2 < len(want[0]) else 0
                    if px[r][x] != exp:
                        fail(f"logo pixel {x2},{y2}")
    # a preview sheet of every frame on a dark background
    pal = [(0, 0, 0)] + [(((v >> 8) & 15) * 17, ((v >> 4) & 15) * 17, (v & 15) * 17) for v in art.PALETTE[1:]]
    cols, pad = 8, 4
    cellw, cellh = 56, 40
    rows_n = (len(preview) + cols - 1) // cols
    img = [[(20, 20, 40)] * (cols * cellw) for _ in range(rows_n * cellh)]
    for i, (name, got, W, H) in enumerate(preview):
        ox, oy = (i % cols) * cellw + pad, (i // cols) * cellh + pad
        for y in range(min(H, cellh - pad)):
            for x in range(min(W, cellw - pad)):
                if got[y][x]:
                    img[oy + y][ox + x] = pal[got[y][x]]
    os.makedirs(os.path.join(ROOT, "build"), exist_ok=True)
    with open(os.path.join(ROOT, "build/sprites_preview.ppm"), "wb") as f:
        f.write(f"P6\n{cols * cellw} {rows_n * cellh}\n255\n".encode())
        for row in img:
            f.write(bytes(v for px in row for v in px))
    print(f"check_assets: {k} sprite frames, {n * n} ground heights, the logo: all match the art")


main()
