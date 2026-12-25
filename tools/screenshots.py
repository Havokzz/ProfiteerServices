"""Crops the raw window shots in media/screenshots/raw to media/screenshots, for the README and the CurseForge page.

    python tools/screenshots.py

Each raw shot is one of the add-on's windows with some of the game around it (take them during /pserv demo, so
every name is made up). The window's gold border is found by its colour. What's outside it is made transparent,
except the close button, which sticks out at the top right.
"""
import pathlib

import numpy as np
from PIL import Image

SHOTS = pathlib.Path(__file__).resolve().parent.parent / "media" / "screenshots"
BUTTON = 39  # size of the close button, from the window's corner
OUT = 2      # how far it sticks out of the window
CORNER = 4   # how much its corners are cut off


def border(rgb):
    """The window's left, top, right and bottom border, as the outermost lines that are mostly gold."""
    r, g, b = (rgb[..., i].astype(int) for i in range(3))
    gold = (r > 130) & (g > 95) & (b < 110) & (r - b > 60) & (r >= g)
    columns = np.flatnonzero(gold.mean(axis=0) > 0.6)
    rows = np.flatnonzero(gold.mean(axis=1) > 0.6)
    if len(columns) < 2 or len(rows) < 2:
        raise SystemExit("couldn't find the window's border")
    return columns[0], rows[0], columns[-1], rows[-1]


for path in sorted((SHOTS / "raw").glob("*.png")):
    pixels = np.array(Image.open(path).convert("RGBA"))
    left, top, right, bottom = border(pixels)
    keep = np.zeros(pixels.shape[:2], bool)
    keep[top:bottom + 1, left:right + 1] = True
    for y in range(max(top - OUT, 0), top + BUTTON):
        cut = max(CORNER - (y - (top - OUT)), CORNER - (top + BUTTON - 1 - y), 0)
        keep[y, right - BUTTON + cut:right + OUT + 1 - cut] = True
    pixels[~keep] = 0
    crop = Image.fromarray(pixels[max(top - OUT, 0):bottom + 1, left:right + OUT + 1])
    crop.save(SHOTS / path.name, optimize=True)
    print(path.name, "border", (int(left), int(top), int(right), int(bottom)), "->", crop.size)
