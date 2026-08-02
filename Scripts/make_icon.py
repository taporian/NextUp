"""Generates the NextUp app icon: a blocky yellow 'N' on a dark tile grid.

Visual language borrowed from TV Time — full-bleed rounded square, a subtly
varied tile mosaic, and one bold letterform built out of those same tiles.
"""
import random
from PIL import Image, ImageDraw

S = 1024                      # master size
GRID = 7                      # tiles per side
TILE = S / GRID
GAP = 5                       # seam between tiles, in master px
RADIUS = int(S * 0.2)         # corner rounding

DARK = (46, 46, 46)
YELLOW = (245, 197, 24)

# Blocky 'N' on the 7x7 grid: two full stems (cols 1 and 5, rows 1-5)
# joined by a descending diagonal.
N_TILES = set()
for row in range(1, 6):
    N_TILES.add((1, row))
    N_TILES.add((5, row))
for i in range(1, 4):
    N_TILES.add((1 + i, 1 + i))


def vary(color, amount):
    return tuple(max(0, min(255, c + amount)) for c in color)


img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
draw = ImageDraw.Draw(img)

# Base plate, so seams read as darker grout rather than transparency.
draw.rounded_rectangle([0, 0, S - 1, S - 1], radius=RADIUS, fill=vary(DARK, -12))

rng = random.Random(7)  # fixed seed => icon is reproducible across runs
for col in range(GRID):
    for row in range(GRID):
        x0 = col * TILE + GAP / 2
        y0 = row * TILE + GAP / 2
        x1 = (col + 1) * TILE - GAP / 2
        y1 = (row + 1) * TILE - GAP / 2

        if (col, row) in N_TILES:
            fill = vary(YELLOW, rng.randint(-18, 26))
        else:
            fill = vary(DARK, rng.randint(-6, 9))

        draw.rectangle([x0, y0, x1, y1], fill=fill)

# Clip the whole mosaic back to the rounded-square silhouette.
mask = Image.new("L", (S, S), 0)
ImageDraw.Draw(mask).rounded_rectangle([0, 0, S - 1, S - 1], radius=RADIUS, fill=255)
img.putalpha(mask)

OUT = "/Users/chris/Documents/Works/NextUp/NextUp/Assets.xcassets/AppIcon.appiconset"
for size, name in [
    (16, "icon_16x16.png"), (32, "icon_16x16@2x.png"),
    (32, "icon_32x32.png"), (64, "icon_32x32@2x.png"),
    (128, "icon_128x128.png"), (256, "icon_128x128@2x.png"),
    (256, "icon_256x256.png"), (512, "icon_256x256@2x.png"),
    (512, "icon_512x512.png"), (1024, "icon_512x512@2x.png"),
]:
    img.resize((size, size), Image.LANCZOS).save(f"{OUT}/{name}")

img.resize((512, 512), Image.LANCZOS).save(
    "/private/tmp/claude-501/-Users-chris-Documents-Works-NextUp/"
    "34a5b585-445c-402f-abf5-7869ad3c8fda/scratchpad/preview.png"
)
print("wrote icons")
