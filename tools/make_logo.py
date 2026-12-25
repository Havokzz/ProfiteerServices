"""Draws Profiteer Services' logo as 40x40 pixel art, in the same style as the other Havokzz add-ons' logos:
someone asks in chat (the speech bubble), you make it (the hammer) and get paid (Profiteer's coin).

  python make_logo.py concepts   -> media/concepts.png, every concept side by side to choose from
  python make_logo.py <A|B|C|D>  -> media/logo.png (400x400, for CurseForge) and
                                    ProfiteerServices/Media/logo.tga (128x128: the AddOns list)

Concepts:
  A  a parchment speech bubble with a smith's hammer in it, and the coin
  B  a speech bubble with a quest giver's gold "!", and a hammer across its corner
  C  a crafter's hanging shop sign with a hammer, and the coin
  D  a round gold badge with a speech bubble and hammer inside
"""
import math
import os
import sys

from PIL import Image, ImageDraw

G = 40
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)

OUTLINE = "#14100c"
PARCH = ["#9a7a4c", "#c9a970", "#e8d2a0", "#fbefcf"]
GOLD = ["#8a5a0c", "#d99a17", "#ffc93a", "#fff0a6"]
STEEL = ["#4a5568", "#7f8ca3", "#b4c0d2", "#eef4fb"]
WOOD = ["#4c2210", "#7a3f1c", "#a4602f", "#c98a4e"]
NIGHT = ["#141a2c", "#1f2840", "#2b3757"]


def rgb(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4)) + (255,)


class Canvas:
    def __init__(self):
        self.px = {}

    def put(self, shape, color_of, outline=OUTLINE):
        """shape: set of (x, y). A 1px outline goes round it, then the shape itself on top."""
        if outline:
            for x, y in shape:
                for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    p = (x + dx, y + dy)
                    if p not in shape:
                        self.px[p] = rgb(outline)
        for x, y in shape:
            c = color_of(x, y) if callable(color_of) else color_of
            self.px[(x, y)] = rgb(c)

    def image(self):
        img = Image.new("RGBA", (G, G), (0, 0, 0, 0))
        for (x, y), c in self.px.items():
            if 0 <= x < G and 0 <= y < G:
                img.putpixel((x, y), c)
        return img


def cells():
    return ((x, y) for x in range(-2, G + 2) for y in range(-2, G + 2))


def seg_dist(x, y, a, b):
    px, py = x + 0.5, y + 0.5
    ax, ay = a
    bx, by = b
    dx, dy = bx - ax, by - ay
    t = max(0.0, min(1.0, ((px - ax) * dx + (py - ay) * dy) / (dx * dx + dy * dy)))
    return math.hypot(px - (ax + t * dx), py - (ay + t * dy))


def stroke(a, b, width):
    return {(x, y) for x, y in cells() if seg_dist(x, y, a, b) <= width / 2}


def disc(cx, cy, r):
    return {(x, y) for x, y in cells() if math.hypot(x + 0.5 - cx, y + 0.5 - cy) <= r}


def ellipse(cx, cy, rx, ry):
    return {(x, y) for x, y in cells() if ((x + 0.5 - cx) / rx) ** 2 + ((y + 0.5 - cy) / ry) ** 2 <= 1}


def ring(cx, cy, r_out, r_in, start=None, end=None):
    """A ring; with start/end (degrees, clockwise from 12 o'clock) only that part of it."""
    out = set()
    for x, y in cells():
        d = math.hypot(x + 0.5 - cx, y + 0.5 - cy)
        if r_in <= d <= r_out:
            if start is not None:
                ang = math.degrees(math.atan2(x + 0.5 - cx, -(y + 0.5 - cy))) % 360
                if not (start <= ang <= end):
                    continue
            out.add((x, y))
    return out


def rect(x0, y0, x1, y1):
    return {(x, y) for x in range(x0, x1 + 1) for y in range(y0, y1 + 1)}


def rounded(x0, y0, x1, y1, cut=2):
    """A rectangle with its corners cut off diagonally."""
    return {(x, y) for x, y in rect(x0, y0, x1, y1)
            if min(x - x0, x1 - x) + min(y - y0, y1 - y) >= cut}


def lit(cx, cy, scale, tones):
    """Shade by position: lighter toward the top left, darker toward the bottom right."""
    def tone(x, y):
        v = ((x + 0.5 - cx) + (y + 0.5 - cy)) / scale
        i = int(round((1 - v) / 2 * (len(tones) - 1)))
        return tones[max(0, min(len(tones) - 1, i))]
    return tone


# Pieces ------------------------------------------------------------------------------------------------

def bubble(c, x0, y0, x1, y1, tail=6, tones=PARCH):
    """A speech bubble whose tail points down and to the left."""
    body = rounded(x0, y0, x1, y1, cut=3)
    tx = x0 + 5
    for i in range(tail):
        body |= {(x, y1 + 1 + i) for x in range(tx, tx + tail - i)}
    c.put(body, lit((x0 + x1) / 2, (y0 + y1) / 2, (x1 - x0) * 0.9, tones))
    return body


def hammer(c, hx, hy, length, half, thick, dark=OUTLINE):
    """A smith's hammer: the head centred on (hx, hy) lying along "\\", the handle running down to the left."""
    r = math.sqrt(2)
    handle = stroke((hx, hy), (hx - length / r, hy + length / r), 2.9)
    end = stroke((hx - (length - 2.2) / r, hy + (length - 2.2) / r), (hx - length / r, hy + length / r), 3.6)

    def wood(x, y):
        v = ((x + 0.5 - hx) + (y + 0.5 - hy)) / r
        return WOOD[3] if v < -0.6 else WOOD[2] if v < 0.5 else WOOD[1]
    c.put(handle | end, wood, outline=dark)
    for p in end:
        c.px[p] = rgb(GOLD[2] if (p[0] + p[1]) < hx + hy - 0.5 else GOLD[1])

    def uv(x, y):
        dx, dy = x + 0.5 - hx, y + 0.5 - hy
        return (dx + dy) / r, (dx - dy) / r  # along the head, and away from the handle
    head = {(x, y) for x, y in cells() if abs(uv(x, y)[0]) <= half and abs(uv(x, y)[1]) <= thick}

    def steel(x, y):
        u, v = uv(x, y)
        if abs(u) <= 1.2:
            return GOLD[2] if v > 0 else GOLD[1]
        tone = 3 if v > thick * 0.45 else 2 if v > -thick * 0.15 else 1 if v > -thick * 0.65 else 0
        return STEEL[max(0, tone - (1 if u > half * 0.55 else 0))]
    c.put(head, steel, outline=dark)


def coin(c, cx, cy, r):
    face = disc(cx, cy, r)
    c.put(face, lit(cx, cy, r * 1.6, GOLD))
    for p in ring(cx, cy, r - 1.2, r - 2.2):
        if p in face:
            c.px[p] = rgb(GOLD[0])
    for x, y in face:
        if math.hypot(x + 0.5 - (cx - r * 0.35), y + 0.5 - (cy - r * 0.35)) < r * 0.3:
            c.px[(x, y)] = rgb(GOLD[3])


# Concepts ----------------------------------------------------------------------------------------------

def concept_a():
    c = Canvas()
    bubble(c, 2, 2, 35, 28, tail=8)
    hammer(c, 22, 12.5, 15.5, 7.4, 3.3)
    coin(c, 31.5, 30.5, 6.5)
    return c.image()


def concept_b():
    c = Canvas()
    bubble(c, 2, 2, 31, 27, tail=7)
    mark = {(x, y) for y in range(5, 18) for x in range(2, 32)
            if abs(x + 0.5 - 13) <= 3.2 - (y - 5) * 0.11}
    c.put(mark | disc(13, 22, 2.4), lit(13, 14, 14, GOLD))
    hammer(c, 31, 20, 17, 6.6, 3.0)
    return c.image()


def concept_c():
    c = Canvas()
    c.put(rect(2, 3, 37, 5), lambda x, y: WOOD[3 if y == 3 else 2 if y == 4 else 1])
    for x in (9, 30):
        c.put(rect(x, 7, x, 10), lambda x, y: STEEL[2 if y % 2 else 1])
    board = rounded(3, 12, 36, 33, cut=2)
    c.put(board, lambda x, y: WOOD[1 if (y - 12) % 6 == 5 else 2 if (x * 3 + y * 7) % 11 else 3])
    for p in board:
        x, y = p
        if any(q not in board for q in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1))):
            c.px[p] = rgb(GOLD[2] if x + y < 38 else GOLD[1])
    hammer(c, 22, 18, 14, 6.4, 2.8)
    coin(c, 32, 31.5, 6)
    return c.image()


def concept_d():
    c = Canvas()
    coin(c, 20, 20, 19.5)
    c.put(disc(20, 20, 16), lit(20, 20, 30, NIGHT), outline=GOLD[0])
    bubble(c, 8, 9, 31, 25, tail=5)
    hammer(c, 21.5, 14.5, 11, 5.4, 2.4)
    return c.image()


CONCEPTS = {"A": concept_a, "B": concept_b, "C": concept_c, "D": concept_d}


def concepts_sheet():
    big = 240
    sheet = Image.new("RGBA", (len(CONCEPTS) * (big + 40) + 20, big + 90), (236, 232, 224, 255))
    draw = ImageDraw.Draw(sheet)
    for i, (key, make) in enumerate(CONCEPTS.items()):
        x = 20 + i * (big + 40)
        art = make()
        sheet.alpha_composite(art.resize((big, big), Image.NEAREST), (x, 20))
        sheet.alpha_composite(art.resize((40, 40), Image.NEAREST), (x, big + 30))
        draw.text((x + 60, big + 40), key, fill=(20, 16, 12, 255))
    out = os.path.join(ROOT, "media", "concepts.png")
    os.makedirs(os.path.dirname(out), exist_ok=True)
    sheet.save(out)
    print("saved", out)


def final(key):
    art = CONCEPTS[key]()
    out = os.path.join(ROOT, "media", "logo.png")
    os.makedirs(os.path.dirname(out), exist_ok=True)
    art.resize((400, 400), Image.NEAREST).save(out)
    print("saved", out)
    # 40px art at exactly 3x in the middle of a 128x128 texture (a power of two), uncompressed 32-bit TGA
    game = os.path.join(ROOT, "ProfiteerServices", "Media", "logo.tga")
    os.makedirs(os.path.dirname(game), exist_ok=True)
    tile = Image.new("RGBA", (128, 128), (0, 0, 0, 0))
    tile.alpha_composite(art.resize((120, 120), Image.NEAREST), (4, 4))
    tile.save(game, compression=None)
    print("saved", game)


if __name__ == "__main__":
    arg = sys.argv[1] if len(sys.argv) > 1 else "concepts"
    if arg == "concepts":
        concepts_sheet()
    else:
        final(arg.upper())
