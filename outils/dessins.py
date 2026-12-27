#!/usr/bin/env python3
"""Convertit les dessins d'origine (art/*.png) en données ca65 :
dessins.py art/ sortie.inc [apercu.png]"""
import sys
from pathlib import Path
from PIL import Image

ART, OUT = Path(sys.argv[1]), sys.argv[2]


def pixels(name):
    im = Image.open(ART / f"{name}.png").convert("L")
    return [[im.getpixel((x, y)) > 128 for x in range(im.width)] for y in range(im.height)]


def to_bytes(row):
    return [sum(b << (7 - i) for i, b in enumerate(row[x:x + 8])) for x in range(0, len(row), 8)]


lines = ["; Fichier généré par outils/dessins.py : ne pas modifier."]


def table(label, data):
    lines.append(f"{label}:")
    for i in range(0, len(data), 16):
        lines.append("        .byte " + ",".join(f"${v:02X}" for v in data[i:i + 16]))


# --- Sprites : dino 16x10 (2 octets par ligne), autres 8x10.
for name in ("DINO1", "DINO2", "CACTUS", "BIRD1", "BIRD2", "ROCK1", "ROCK2"):
    rows = pixels(name)
    assert len(rows) == 10
    table("art_" + name.lower(), [b for r in rows for b in to_bytes(r)])

# --- Décor fixe : pixels doublés comme sur le Minitel, découpés en caractères.
GREY, YELLOW, WHITE, LBLUE = 12, 7, 1, 14
FIRST = 64 + 16                      # 64-79 : le sol animé
STAMPS = [("STAR3", 0, 2, LBLUE), ("CLOUD1", 3, 7, GREY), ("CLOUD2A", 9, 7, GREY),
          ("STAR1", 10, 4, WHITE), ("STAR2", 20, 2, LBLUE), ("STAR3", 21, 6, WHITE),
          ("CLOUD1", 30, 2, GREY), ("CLOUD2B", 36, 2, YELLOW), ("STAR3", 34, 5, WHITE),
          ("STAR2", 29, 7, WHITE), ("STAR1", 2, 14, LBLUE), ("STAR3", 5, 12, WHITE),
          ("STAR3", 38, 12, LBLUE)]
chars, cells = [], {}
for name, col, row, color in STAMPS:
    big = [[p for p in r for _ in (0, 1)] for r in pixels(name) for _ in (0, 1)]
    while len(big) % 8:
        big.append([False] * len(big[0]))
    for cy in range(len(big) // 8):
        for cx in range(len(big[0]) // 8):
            glyph = tuple(to_bytes(big[cy * 8 + i][cx * 8:cx * 8 + 8])[0] for i in range(8))
            if not any(glyph):
                continue
            if glyph not in chars:
                chars.append(glyph)
            pos = (row + cy) * 40 + col + cx
            assert pos not in cells, (name, col, row)
            assert row + cy not in (0, 10, 11) and row + cy < 21, (name, row + cy)
            cells[pos] = (FIRST + chars.index(glyph), color)
assert FIRST + len(chars) <= 128, len(chars)
table("decor_chars", [b for c in chars for b in c])
lines.append(f"DECOR_BYTES = {len(chars) * 8}")
# Suites de cases : position (2 octets), longueur, couleur, caractères ; fin = $FF.
runs = []
for pos in sorted(cells):
    code, color = cells[pos]
    if runs and runs[-1][0] + len(runs[-1][2]) == pos and runs[-1][1] == color and pos % 40:
        runs[-1][2].append(code)
    else:
        runs.append([pos, color, [code]])
data = []
for pos, color, codes in runs:
    data += [pos >> 8, pos & 255, len(codes), color] + codes
table("decor_runs", data + [255])

# --- Sol : trois bandes de cailloux de période 64 points.
for i, dashes in enumerate([[(3, 3), (18, 2), (35, 3), (52, 5)],
                            [(9, 5), (27, 3), (44, 2), (58, 3)],
                            [(0, 2), (14, 3), (31, 6), (49, 3)]]):
    row = [False] * 64
    for x, w in dashes:
        for k in range(w):
            row[(x + k) % 64] = True
    table(f"sol_bande{i}", to_bytes(row))

# --- Accueil : 160x110 ramené à 160x100 en retirant 10 lignes de ciel vide.
splash = pixels("SPLASH")
assert not any(any(r) for r in splash[29:33])
cut = [y for y in range(20, 40) if not any(r for r in [any(splash[y])])][:10]
if len(cut) < 10:                    # le bas du nuage de gauche occupe quelques lignes
    cut = [y for y in range(18, 40) if not any(splash[y])][:10]
splash = [r for y, r in enumerate(splash) if y not in cut]
assert len(splash) == 100, len(splash)
FONT = {"D": "11110 10001 10001 10001 10001 10001 11110", "I": "111 010 010 010 010 010 111",
        "N": "10001 11001 11001 10101 10011 10011 10001", "O": "01110 10001 10001 10001 10001 10001 01110"}
x0 = 58
for letter in "DINO":
    g = FONT[letter].split()
    for gy, bits in enumerate(g):
        for gx, b in enumerate(bits):
            if b == "1":
                for dy in (0, 1):
                    for dx in (0, 1):
                        splash[6 + gy * 2 + dy][x0 + gx * 2 + dx] = True
    x0 += len(g[0]) * 2 + 3
table("accueil", [b for r in splash for b in to_bytes(r)])

# Couleur de chaque case de l'accueil.
cmap = [[14] * 40 for _ in range(25)]


def rect(c, r, w, h, col):
    for y in range(r, r + h):
        for x in range(c, c + w):
            cmap[y][x] = col


rect(34, 0, 6, 3, 7)                 # lune
rect(28, 0, 7, 3, 12)                # son nuage
rect(14, 1, 14, 5, 13)               # titre
rect(0, 8, 40, 1, 14)
rect(0, 21, 40, 4, 7)                # sable
rect(30, 18, 10, 3, 8)               # montagnes
rect(33, 21, 7, 3, 12)               # rochers
rect(6, 13, 16, 8, 13)               # dino
rect(28, 14, 6, 7, 5)                # grand cactus
rect(23, 19, 4, 2, 5)
rect(0, 18, 4, 3, 5)
rect(7, 7, 24, 3, 1)                 # textes
rect(0, 12, 40, 1, 11)
rect(4, 20, 7, 1, 7)
rect(14, 20, 1, 1, 7), rect(19, 20, 4, 1, 7), rect(27, 20, 1, 1, 7)
# Pattes : on remplit le blanc du dino depuis son corps ; une case devient
# verte quand l'essentiel de ses points allumés lui appartient.
corps, pile = set(), [(55, 80), (69, 87), (68, 90)]
while pile:
    x, y = pile.pop()
    if (x, y) in corps or not (0 <= x < 160 and 0 <= y < 100) or not splash[y][x]:
        continue
    corps.add((x, y))
    pile += [(x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)]
assert 300 < len(corps) < 3000, len(corps)
for r in range(21, 25):
    for c in range(9, 20):
        lit = [(x, y) for y in range(r * 4, r * 4 + 4) for x in range(c * 4, c * 4 + 4) if splash[y][x]]
        cmap[r][c] = 13 if 2 * sum(p in corps for p in lit) > len(lit) else 7
flat = [c for r in cmap for c in r]
rle, i = [], 0
while i < 1000:
    n = 1
    while i + n < 1000 and flat[i + n] == flat[i] and n < 255:
        n += 1
    rle += [n, flat[i] << 4]
    i += n
table("accueil_couleurs", rle + [0])

open(OUT, "w").write("\n".join(lines) + "\n")
print(f"{len(chars)} caractères de décor, {len(data)} octets de placement, "
      f"{len(rle)} octets de couleurs, lignes retirées {cut}")
