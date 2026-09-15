#!/usr/bin/env python
"""
Generates the Beer Bottle glass texture set for OTT Labs/Bottle Glass PC.

Developed by Cyrie.

The shader projects these cylindrically from object space, NOT through the mesh
UVs: U is the angle around the bottle axis with the seam at the back, V is height
from the base (v 0) to the lip (v 1). So the layout here is in bottle proportions,
not an unwrap, and the same set fits any bottle mesh with the same profile.

X wraps, so every field is generated with wrap-around blur and wrap-aware normal
differencing; a seam in these would show as a hard line down the back of the glass.

    python BottleTextureGen.py                  every brand plus the shared maps
    python BottleTextureGen.py Stout "Wine Worn" only those brands
    python BottleTextureGen.py --template       Bottle Label Template.ora for GIMP
    python BottleTextureGen.py --shape all      the moulded-pattern normal maps of the SHAPES
    python BottleTextureGen.py --from "My Label.png" --suffix " Mine" --damage 0.85 --tear 0.6
                                                a hand-painted label, aged, plus its normal
"""

import os
import io
import zipfile
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter

OUT = os.path.dirname(os.path.abspath(__file__))
SIZE = 1024
WEAR_SIZE = 512
# the three IBM Plex Serif faces ship with the package (OFL, see Fonts/OFL.txt);
# the world's full Plex set is the fallback for a checkout without them
SERIF = os.path.join(OUT, "Fonts")
if not os.path.isdir(SERIF):
    SERIF = os.path.abspath(os.path.join(
        OUT, "..", "..", "Source",
        "IBM_Plex_Mono,IBM_Plex_Sans,IBM_Plex_Serif", "IBM_Plex_Serif"))

# bottle bands in V (0 = base, 1 = lip), matching the 0.24 m longneck profile
BODY_LABEL = (0.10, 0.48)
NECK_LABEL = (0.63, 0.775)
# the printed design sits on the front facing only, roughly a third of the way
# round; spreading it over the full wrap would bend it away round the sides
FRONT_HALF = 168
HEEL_V     = 0.055
NECK_RING  = 0.815

# One entry per bottle variant. The module-level PAPER/INK/ACCENT are rebound by
# apply_brand, so the drawing code below needs no brand argument threaded through it.
BRANDS = [
    dict(suffix="", emblem="moon", damage=0.65,
         paper=(232, 221, 194), paper_d=(206, 191, 158),
         ink=(28, 62, 52), accent=(140, 58, 46),
         arc="MOONWATER", title="ISLE LAGER",
         sub="BREWED ON THE ISLE", foot="EST. 1867   .   330 ML",
         neck="MOONWATER"),
    dict(suffix=" Pale", emblem="gate", damage=0.4,
         paper=(245, 242, 233), paper_d=(223, 217, 202),
         ink=(30, 57, 92), accent=(178, 142, 62),
         arc="WHALEGATE", title="WHITE ALE",
         sub="BREWED AT THE WHALEGATE", foot="EST. 1902   .   330 ML",
         neck="WHALEGATE"),
    dict(suffix=" Worn", emblem="moon", damage=0.92, tear=0.78,
         paper=(228, 216, 190), paper_d=(198, 182, 150),
         ink=(44, 44, 40), accent=(122, 60, 46),
         arc="MOONWATER", title="ISLE LAGER",
         sub="BREWED ON THE ISLE", foot="EST. 1867   .   330 ML",
         neck=None),
    dict(suffix=" Otter", emblem="otter", damage=0.35,
         paper=(240, 229, 203), paper_d=(213, 198, 166),
         ink=(58, 40, 26), accent=(178, 108, 42),
         arc="OTT LABS", title="OTTER BEER",
         sub="BREWED AT THE HOLT", foot="EST. 1921   .   330 ML",
         neck="OTTER"),
    # Wine. Taller, narrower label sitting lower on the body, no neck band because
    # the foil capsule covers that, and far less damage: a bottle that has been lying
    # in a cellar has not been handled the way a crate of beer has.
    dict(suffix=" Wine", emblem="gate", damage=0.22,
         body=(0.09, 0.52),
         paper=(244, 239, 226), paper_d=(219, 211, 192),
         ink=(46, 24, 30), accent=(150, 120, 60),
         arc="MOONWATER", title="ISLE RED",
         sub="GROWN ON THE ISLE", foot="EST. 1841   .   750 ML",
         neck=None),
    dict(suffix=" White", emblem="gate", damage=0.2,
         body=(0.09, 0.52),
         paper=(246, 243, 231), paper_d=(223, 218, 200),
         ink=(38, 50, 42), accent=(168, 140, 70),
         arc="MOONWATER", title="ISLE WHITE",
         sub="GROWN ON THE ISLE", foot="EST. 1841   .   750 ML",
         neck=None),
    dict(suffix=" Rose", emblem="gate", damage=0.2,
         body=(0.09, 0.52),
         paper=(247, 239, 237), paper_d=(226, 210, 208),
         ink=(72, 34, 44), accent=(192, 132, 130),
         arc="MOONWATER", title="ISLE ROSE",
         sub="GROWN ON THE ISLE", foot="EST. 1841   .   750 ML",
         neck=None),
    # Federweisser is not a finished wine: it is must that is still fermenting, so
    # it is cloudy, it is fizzing, and it ships under a VENTED cap rather than a
    # capsule because it is still making gas. The label is the rustic one of the
    # set - shorter, a neck band, and more handling on it.
    dict(suffix=" Feder", emblem="moon", damage=0.45,
         body=(0.09, 0.52),
         paper=(241, 236, 216), paper_d=(216, 208, 182),
         ink=(54, 50, 30), accent=(188, 158, 62),
         arc="MOONWATER", title="FEDERWEISSER",
         sub="JUNGER WEIN", foot="DIESES JAHR   .   750 ML",
         neck="FEDERWEISSER"),
    # A red that has been through a lot: the Worn beer's abrasion and tear on the
    # wine's label geometry, paper gone to the colour of old tea, the ink faded.
    dict(suffix=" Wine Worn", emblem="gate", damage=0.92, tear=0.78,
         body=(0.09, 0.52),
         paper=(222, 208, 180), paper_d=(190, 174, 144),
         ink=(60, 44, 46), accent=(132, 108, 62),
         arc="MOONWATER", title="ISLE RED",
         sub="GROWN ON THE ISLE", foot="EST. 1841   .   750 ML",
         neck=None),
    # The popular drinks, every one of them handled hard. Appended, so the
    # brands above keep their draws from the shared generator.
    dict(suffix=" Stout", emblem="moon", damage=0.88, tear=0.60,
         paper=(214, 198, 170), paper_d=(176, 158, 128),
         ink=(28, 24, 22), accent=(170, 120, 52),
         arc="MOONWATER", title="ISLE STOUT",
         sub="DRY STOUT OF THE ISLE", foot="EST. 1867   .   330 ML",
         neck="MOONWATER"),
    dict(suffix=" Cider", emblem="gate", damage=0.82, tear=0.50,
         paper=(236, 226, 190), paper_d=(206, 192, 150),
         ink=(80, 52, 24), accent=(196, 150, 60),
         arc="WHALEGATE", title="ISLE CIDER",
         sub="PRESSED AT THE WHALEGATE", foot="EST. 1902   .   330 ML",
         neck="WHALEGATE"),
    dict(suffix=" Cola", emblem="moon", damage=0.90, tear=0.70,
         paper=(188, 34, 36), paper_d=(150, 24, 26),
         ink=(245, 240, 232), accent=(245, 240, 232),
         arc="MOONWATER", title="ISLE COLA",
         sub="FIZZ OF THE ISLE", foot="EST. 1931   .   330 ML",
         neck="COLA"),
    dict(suffix=" Lemon", emblem="gate", damage=0.80, tear=0.45,
         paper=(240, 232, 160), paper_d=(214, 204, 120),
         ink=(60, 90, 50), accent=(230, 180, 40),
         arc="WHALEGATE", title="LEMON SODA",
         sub="SHARP AS THE SEA WIND", foot="EST. 1948   .   330 ML",
         neck="LEMON"),
    dict(suffix=" Brut", emblem="gate", damage=0.70, tear=0.40,
         body=(0.09, 0.52),
         paper=(240, 236, 226), paper_d=(212, 206, 190),
         ink=(40, 44, 60), accent=(180, 150, 80),
         arc="MOONWATER", title="ISLE BRUT",
         sub="METHODE OF THE ISLE", foot="EST. 1841   .   750 ML",
         neck=None),
    dict(suffix=" Malt", emblem="otter", damage=0.85, tear=0.55,
         body=(0.12, 0.46),
         paper=(222, 210, 186), paper_d=(188, 172, 140),
         ink=(36, 30, 26), accent=(140, 96, 40),
         arc="OTT LABS", title="OTTER MALT",
         sub="TWELVE YEARS IN OAK", foot="EST. 1921   .   700 ML",
         neck=None),
    # a drink that lights itself: dark paper, print the colour of the glow
    dict(suffix=" Glow", emblem="moon", damage=0.86, tear=0.60,
         paper=(30, 34, 44), paper_d=(18, 20, 28),
         ink=(140, 255, 220), accent=(90, 230, 255),
         arc="MOONWELL", title="GLOW TONIC",
         sub="BOTTLED LIGHT OF THE MOONWELL", foot="EST. 2026   .   330 ML",
         neck="MOONWELL"),
    # The whiskies. Each sits on a BottleShapeGen shape (`shape`), so its band is
    # given in that shape's own v (height over lip plus stopper) and its paper is a
    # FRONT label (`paper_u`) rather than a band round the bottle, with the artwork
    # narrowed (`front_half`) to the face it sits on.
    dict(suffix=" Bourbon", shape="Decanter", emblem="otter", damage=0.70, tear=0.35,
         body=(0.215, 0.51), paper_u=(0.39, 0.61), front_half=100,
         paper=(240, 230, 200), paper_d=(206, 190, 150),
         ink=(58, 36, 18), accent=(184, 140, 50),
         arc="WALLFOOT", title="BOURBON",
         sub="AGED FOUR YEARS", foot="EST. 1888   .   750 ML",
         neck=None),
    dict(suffix=" Peat", shape="Scotch", emblem="moon", damage=0.80, tear=0.50,
         body=(0.16, 0.48), paper_u=(0.33, 0.67),
         paper=(232, 228, 216), paper_d=(196, 190, 174),
         ink=(30, 42, 36), accent=(58, 106, 96),
         arc="MOONHORN", title="ISLAND PEAT",
         sub="PEATED SINGLE MALT", foot="EST. 1824   .   700 ML",
         neck=None),
    dict(suffix=" Blend", shape="Flask", emblem="gate", damage=0.85, tear=0.60,
         body=(0.157, 0.607), paper_u=(0.35, 0.65), front_half=120,
         paper=(216, 200, 160), paper_d=(180, 162, 120),
         ink=(42, 30, 20), accent=(138, 42, 32),
         arc="WHALEGATE", title="OLD BLEND",
         sub="BLENDED SCOTCH WHISKY", foot="EST. 1901   .   200 ML",
         neck=None),
    dict(suffix=" Rye", shape="Dumpy", emblem="otter", damage=0.75, tear=0.45,
         body=(0.12, 0.516), paper_u=(0.32, 0.68),
         paper=(42, 36, 32), paper_d=(26, 22, 20),
         ink=(232, 220, 192), accent=(200, 154, 64),
         arc="SALT HOUSE", title="STRAIGHT RYE",
         sub="CASK STRENGTH", foot="EST. 1911   .   700 ML",
         neck=None),
]

# The SHAPES from BottleShapeGen carry no paper: their decoration is moulded into
# the glass, so each gets a normal map of its own with the pattern as relief, and
# the transparent "Bottle Label None.png". v ranges are heights over the shape's
# full height (lip plus stopper), the way the glass projects them.
SHAPES = {
    "Gourd":   dict(patterns=[]),
    "Spire":   dict(patterns=[("scales", dict(v=(0.06, 0.24), nu=28, rows=5, amp=0.9)),
                              ("dots",   dict(v=(0.27, 0.56), nu=36, rows=9, amp=0.6, rd=0.36))]),
    "Hobnail": dict(patterns=[("dots",   dict(v=(0.05, 0.66), nu=30, rows=13, amp=1.0, rd=0.40))]),
    "Quilted": dict(patterns=[("quilt",  dict(v=(0.04, 0.60), nu=16, nv=14, amp=0.9,
                                              panel=(0.43, 0.57, 0.14, 0.50)))]),
    "Onion":   dict(patterns=[("flutes", dict(v=(0.03, 0.42), n=24, amp=0.7)),
                              ("dots",   dict(v=(0.54, 0.73), nu=26, rows=4, amp=0.8, rd=0.40))]),
    "Turban":  dict(patterns=[("flutes", dict(v=(0.0, 0.21), n=22, amp=1.0)),
                              ("rings",  dict(v=(0.37, 0.56), n=5, amp=0.8))]),
    # the whisky shapes: cut glass on the decanter, the rest plain
    "Decanter": dict(patterns=[("quilt", dict(v=(0.04, 0.62), nu=12, nv=6, amp=0.9))]),
    "Scotch":   dict(patterns=[]),
    "Flask":    dict(patterns=[]),
    "Dumpy":    dict(patterns=[]),
}

B = BRANDS[0]
PAPER = PAPER_D = INK = ACCENT = None


def apply_brand(b):
    global B, PAPER, PAPER_D, INK, ACCENT
    B = b
    PAPER, PAPER_D, INK, ACCENT = b["paper"], b["paper_d"], b["ink"], b["accent"]

apply_brand(BRANDS[0])

rng = np.random.default_rng(20260911)


def font(name, px):
    return ImageFont.truetype(os.path.join(SERIF, name), px)


def ink(t=0.0):
    """Ink lightened toward the paper. ImageDraw REPLACES alpha rather than
    compositing it, so lighter print has to come from the colour: a fill with
    alpha < 255 punches a hole in the label's coverage and turns that print into
    see-through glass."""
    return tuple(int(round(a + (b - a) * t)) for a, b in zip(INK, PAPER)) + (255,)


def v_to_y(v):
    """V (0 at the base) to image row (0 at the top)."""
    return int(round((1.0 - v) * SIZE))


def wrap_blur(img, radius):
    """Blur that wraps in X, so the back seam stays invisible."""
    w, h = img.size
    pad = max(int(radius * 3), 8)
    wide = Image.new(img.mode, (w + 2 * pad, h))
    wide.paste(img.crop((w - pad, 0, w, h)), (0, 0))
    wide.paste(img, (pad, 0))
    wide.paste(img.crop((0, 0, pad, h)), (w + pad, 0))
    wide = wide.filter(ImageFilter.GaussianBlur(radius))
    return wide.crop((pad, 0, w + pad, h))


def arc_text(dst, text, cx, cy, radius, fnt, fill, span_deg, flip=False):
    """Set text on a circular arc, one rotated glyph at a time."""
    widths = [dst.textlength(c, font=fnt) for c in text]
    total = sum(widths)
    if total <= 0:
        return
    ang = -span_deg / 2.0
    for c, w in zip(text, widths):
        step = span_deg * (w / total)
        a = np.radians(ang + step / 2.0)
        glyph = Image.new("RGBA", (int(w) + 24, fnt.size + 24), (0, 0, 0, 0))
        ImageDraw.Draw(glyph).text((12, 12), c, font=fnt, fill=fill)
        rot = glyph.rotate(np.degrees(-a) if not flip else np.degrees(a),
                           resample=Image.BICUBIC, expand=True)
        r = radius if not flip else -radius
        px = cx + np.sin(a) * r - rot.width / 2.0
        py = cy - np.cos(a) * r - rot.height / 2.0
        dst._image.paste(rot, (int(px), int(py)), rot)
        ang += step


def paper_grain(w, h):
    n = rng.normal(0.0, 1.0, (h, w))
    img = Image.fromarray(np.clip(n * 40 + 128, 0, 255).astype(np.uint8), "L")
    fine = wrap_blur(img, 1.1)
    broad = wrap_blur(img, 14.0)
    a = np.asarray(fine, np.float32) - 128.0
    b = (np.asarray(broad, np.float32) - 128.0) * 3.2
    return a * 0.5 + b


def smear(size, along_x, seed, blur_long=41, blur_short=3):
    """Noise dragged along one axis. A wipe is DIRECTIONAL, which is the whole
    difference between a smudge and a stain: isotropic blobs read as mould."""
    r = np.random.default_rng(seed)
    f = r.random((size, size)).astype(np.float32)

    def box(a, k, axis, wrap):
        if k < 2:
            return a
        pad = k // 2
        if wrap:
            ext = np.concatenate([a[:, -pad:], a, a[:, :pad]], axis=1) if axis == 1                 else np.concatenate([a[-pad:], a, a[:pad]], axis=0)
        else:
            ext = np.pad(a, ((pad, pad), (0, 0)) if axis == 0 else ((0, 0), (pad, pad)),
                         mode="edge")
        # leading zero so the running difference keeps the original length
        z = np.zeros((ext.shape[0], 1), np.float32) if axis == 1             else np.zeros((1, ext.shape[1]), np.float32)
        c = np.concatenate([z, np.cumsum(ext, axis=axis)], axis=axis)
        if axis == 1:
            return (c[:, k:] - c[:, :-k]) / k
        return (c[k:] - c[:-k]) / k

    if along_x:
        f = box(f, blur_long, 1, True)
        f = box(f, blur_short, 0, False)
    else:
        f = box(f, blur_long, 0, False)
        f = box(f, blur_short, 1, True)
    f -= f.min()
    return f / max(f.max(), 1e-6)


def scratch_field(size, seed=90210):
    """Fine scuffs. Shared by the normal map (as grooves) and the wear map (as a
    glint mask) so the two cannot disagree about where a scratch is."""
    img = Image.new("F", (size, size), 0.0)
    d = ImageDraw.Draw(img)
    r = np.random.default_rng(seed)
    for _ in range(150):
        x0 = r.uniform(0, size)
        y0 = size * (1.0 - r.uniform(0.04, 0.80))
        ln = r.uniform(8, size * 0.16)
        ang = r.normal(0.0, 0.5) + (0.0 if r.random() < 0.65 else np.pi / 2)
        x1, y1 = x0 + ln * np.cos(ang), y0 + ln * np.sin(ang)
        val = float(r.uniform(0.18, 0.62))
        for off in (-size, 0, size):        # wrap in u
            d.line([x0 + off, y0, x1 + off, y1], fill=val, width=1)
    a = np.asarray(img, np.float32)
    return np.asarray(wrap_blur(
        Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8), "L"), 0.6),
        np.float32) / 255.0


def cellular(size, cells, seed, grid=256):
    """Worley cells, tileable in u, returning (cell_id_value, edge_distance).

    Flaking paint comes away as WHOLE FLAKES with hard edges, so the damage field
    has to have cells in it. Blurred noise thresholds into speckle, and speckle on
    a label reads as dirt or mould rather than as print lifting off."""
    r = np.random.default_rng(seed)
    pts = np.stack([r.random(cells) * grid, r.random(cells) * grid], 1).astype(np.float32)
    pts = np.concatenate([pts, pts + [grid, 0], pts - [grid, 0]], 0)   # wrap in u
    ids = np.tile(r.random(cells).astype(np.float32), 3)

    yy, xx = np.mgrid[0:grid, 0:grid].astype(np.float32)
    f1 = np.full((grid, grid), 1e9, np.float32)
    f2 = np.full((grid, grid), 1e9, np.float32)
    cid = np.zeros((grid, grid), np.float32)
    for k in range(pts.shape[0]):
        d = (xx - pts[k, 0]) ** 2 + (yy - pts[k, 1]) ** 2
        closer = d < f1
        f2 = np.where(closer, f1, np.minimum(f2, d))
        cid = np.where(closer, ids[k], cid)
        f1 = np.where(closer, d, f1)
    edge = np.sqrt(f2) - np.sqrt(f1)

    up = lambda a, mode: np.asarray(Image.fromarray(
        (np.clip(a, 0, 1) * 255).astype(np.uint8), "L").resize((size, size), mode),
        np.float32) / 255.0
    return up(cid, Image.NEAREST), up(edge / (grid * 0.05), Image.BILINEAR)


def contact_weight(size, top, bot, seed):
    """Where a bottle is actually rubbed: hardest along the label's own edges, and
    in two bands at the widest part of the body where bottles touch in a crate.
    Scattering damage uniformly is what makes procedural wear look sprinkled on."""
    r = np.random.default_rng(seed)
    rows = np.arange(size, dtype=np.float32)[:, None]
    edge = np.maximum(np.exp(-((rows - top) / 26.0) ** 2),
                      np.exp(-((rows - bot) / 26.0) ** 2))
    bands = np.zeros_like(edge)
    for frac in (0.30, 0.68):
        bands = np.maximum(bands, np.exp(
            -((rows - (top + (bot - top) * frac)) / (22.0 + r.uniform(0, 14))) ** 2))
    w = np.maximum(edge, bands * 0.85) * np.ones((1, size), np.float32)
    # one side of the bottle faces out of the crate and takes more than the other
    u = np.arange(size, dtype=np.float32)[None, :] / size
    w *= 0.45 + 0.55 * (0.5 + 0.5 * np.cos((u - r.random()) * 2 * np.pi))
    blob = np.asarray(wrap_blur(Image.fromarray(
        (r.random((size, size)) * 255).astype(np.uint8), "L"), 30.0), np.float32) / 255.0
    return np.clip(w * (0.45 + 1.1 * blob), 0, 1)


def label_damage(size, top, bot, amount, inked, seed, tear=0.0):
    """Ink loss, paper loss, creases and a tide stain, composed in that order."""
    r = np.random.default_rng(seed)
    band = ((np.arange(size)[:, None] >= top) & (np.arange(size)[:, None] <= bot)
            ).astype(np.float32)
    wear = contact_weight(size, top, bot, seed + 1)

    # --- ink: whole flakes lift where the label is rubbed, and only where inked
    cid, cedge = cellular(size, 300, seed + 2)
    lift = np.clip((cid - (1.02 - 0.75 * amount)) * 14.0, 0, 1)
    flakes = np.maximum(lift, np.clip(1.0 - cedge * 5.0, 0, 1) * 0.35)
    ink = np.clip(flakes * (0.30 + 1.5 * wear), 0, 1) * inked

    # --- scrapes: directional, following how a bottle is handled
    scr = Image.new("L", (size, size), 0)
    sd = ImageDraw.Draw(scr)
    for _ in range(int(40 + 70 * amount)):
        x0, y0 = r.uniform(0, size), r.uniform(top, bot)
        ln, ang = r.uniform(20, 190), r.normal(0.0, 0.26)
        for off in (-size, 0, size):
            sd.line([x0 + off, y0, x0 + off + ln * np.cos(ang), y0 + ln * np.sin(ang)],
                    fill=int(r.integers(90, 255)), width=int(r.integers(1, 3)))
    scr = np.asarray(wrap_blur(scr, 0.8), np.float32) / 255.0
    ink = np.clip(np.maximum(ink, scr * (0.35 + 0.9 * wear) * inked), 0, 1)

    # --- paper: only where a BROAD area is worn through, never along a hairline
    soft = np.asarray(wrap_blur(Image.fromarray(
        (ink * 255).astype(np.uint8), "L"), 7.0), np.float32) / 255.0
    paper = np.clip((soft * (0.5 + wear) - 0.34) * 4.0, 0, 1) * 0.85 * amount

    # --- tears: the paper edge is eaten inward by a noisy amount along u
    ucurve = np.asarray(wrap_blur(Image.fromarray(
        (r.random((1, size)) * 255).astype(np.uint8), "L"), 6.0), np.float32)[0] / 255.0
    for edge_row, sgn in ((top, 1.0), (bot, -1.0)):
        depth = (4.0 + 26.0 * amount) * np.clip(ucurve * 1.6 - 0.45, 0, 1)
        rows = np.arange(size, dtype=np.float32)[:, None]
        into = sgn * (rows - edge_row)
        paper = np.maximum(paper, np.clip(1.0 - into / np.maximum(depth[None, :], 1e-3), 0, 1)
                           * (into > -2.0))

    # --- sheets: past a certain point a label does not wear away, it comes OFF.
    # Soaked paper lifts in pieces, so whole regions go at once and what is left is
    # a few ragged islands. Abrasion alone can never get there: push `amount` high
    # enough to strip this much and the survivors are lace rather than fragments.
    if tear > 0.001:
        big = np.asarray(wrap_blur(Image.fromarray(
            (r.random((size, size)) * 255).astype(np.uint8), "L"), 20.0), np.float32) / 255.0
        # a fine octave on the THRESHOLD field, so the tear runs along a ragged
        # fibre line instead of cutting a smooth blob out of the paper
        # small amplitude ON PURPOSE: this only has to wobble the boundary. Give it
        # enough to rival the big field near the threshold and the label stops
        # tearing into sheets and dissolves into confetti instead.
        fine = np.asarray(wrap_blur(Image.fromarray(
            (r.random((size, size)) * 255).astype(np.uint8), "L"), 3.0), np.float32) / 255.0
        sheets = big + (fine - 0.5) * 0.045
        sheets = (sheets - sheets.min()) / max(sheets.max() - sheets.min(), 1e-6)
        thr = float(np.quantile(sheets, np.clip(tear, 0, 0.97)))
        paper = np.maximum(paper, np.clip((thr - sheets) * 22.0, 0, 1))

    # --- creases: a highlight with its shadow beside it
    crease = np.zeros((size, size), np.float32)
    rows = np.arange(size, dtype=np.float32)[:, None]
    for _ in range(2 + int(2 * amount)):
        cy = r.uniform(top + 25, bot - 25)
        line = cy + r.normal(0.0, 24.0) * (np.arange(size, dtype=np.float32) / size - 0.5)
        d = rows - line[None, :]
        crease += np.exp(-(d / 2.0) ** 2) - 0.5 * np.exp(-((d - 3.5) / 3.2) ** 2)

    # --- tide line: water wicks up and dries, leaving the ring darkest
    wet = np.asarray(wrap_blur(Image.fromarray(
        (r.random((size, size)) * 255).astype(np.uint8), "L"), 34.0), np.float32) / 255.0
    wet = np.clip((wet - 0.47) * 6.0, 0, 1)
    ring = np.abs(np.gradient(wet, axis=0)) + np.abs(np.gradient(wet, axis=1))
    stain = np.clip(wet * 0.35 + ring * 26.0, 0, 1) * amount

    return dict(ink=ink * band, paper=np.clip(paper, 0, 1) * band,
                crease=np.clip(crease, -1, 1) * band, stain=stain * band)


def age_label(rgb, a, top, bot, damage, tear, r):
    """Grain, staining, rubbed print, torn paper: the wear pass, on any label.

    rgb is float32 HxWx3 paper and print, a is float32 HxW coverage 0..1, top
    and bot the rows the body label spans, r the generator to draw from (the
    draws come in the same order as before, so the brands keep their look).
    Returns the aged (rgb, a). Shared by the brands and by --from, which ages a
    label painted by hand."""
    grain = paper_grain(SIZE, SIZE)[:, :, None]
    rgb = np.clip(rgb + grain * 0.55, 0, 255)

    stain = Image.fromarray(
        np.clip(r.normal(0, 1, (SIZE, SIZE)) * 255, 0, 255).astype(np.uint8), "L")
    stain = np.asarray(wrap_blur(stain, 26.0), np.float32) / 255.0
    stain = np.clip((stain - 0.46) * 5.0, 0, 1)[:, :, None]
    rgb = rgb * (1.0 - stain * 0.30) + np.float32(PAPER_D) * (stain * 0.30)

    # damage: ink first, then paper, then the water that got at it
    lum = rgb[:, :, 0] * 0.299 + rgb[:, :, 1] * 0.587 + rgb[:, :, 2] * 0.114
    inked = 1.0 - np.clip(lum / 190.0, 0, 1)
    dmg = label_damage(SIZE, top, bot, damage, inked, int(r.integers(0, 1 << 30)), tear)

    rgb = rgb * (1.0 - dmg["ink"] * 0.95)[:, :, None] \
        + np.float32(PAPER) * (dmg["ink"] * 0.95)[:, :, None]
    rgb = rgb * (1.0 - dmg["stain"] * 0.5)[:, :, None] \
        + np.float32(PAPER_D) * (dmg["stain"] * 0.5)[:, :, None]
    rgb = np.clip(rgb + dmg["crease"][:, :, None] * 26.0, 0, 255)

    a = a * (1.0 - dmg["paper"])
    scuff = Image.fromarray(
        np.clip(r.normal(0, 1, (SIZE, SIZE)) * 255, 0, 255).astype(np.uint8), "L")
    scuff = np.asarray(wrap_blur(scuff, 5.0), np.float32) / 255.0
    a = a * (1.0 - np.clip((scuff - 0.62) * 6.0, 0, 1) * 0.85)
    return rgb, a


def draw_emblem(kind, size=112):
    """The brand emblem on a square of paper, drawn at the beer's size (radius 44)
    and scaled by the caller for a narrower front."""
    tmp = Image.new("RGBA", (size, size), PAPER + (255,))
    d = ImageDraw.Draw(tmp)
    ex = ey = size // 2
    er = 44
    if kind == "moon":
        # crescent over waves: a disc with a second disc carved out of it
        d.ellipse([ex - er, ey - er, ex + er, ey + er], outline=INK + (255,), width=3)
        d.ellipse([ex - 27, ey - 27, ex + 27, ey + 27], fill=INK + (255,))
        d.ellipse([ex - 13, ey - 32, ex + 41, ey + 22], fill=PAPER + (255,))
    elif kind == "gate":
        # a gate: an arch on two piers, carved the same way so the opening is paper
        d.ellipse([ex - er, ey - er, ex + er, ey + er], outline=INK + (255,), width=3)
        d.pieslice([ex - 30, ey - 26, ex + 30, ey + 34], 180, 360, fill=INK + (255,))
        d.rectangle([ex - 30, ey + 4, ex + 30, ey + 30], fill=INK + (255,))
        d.pieslice([ex - 17, ey - 13, ex + 17, ey + 21], 180, 360, fill=PAPER + (255,))
        d.rectangle([ex - 17, ey + 4, ex + 17, ey + 30], fill=PAPER + (255,))
    else:
        # an otter head, chin clear of the waves below so they read as the water it
        # is swimming in; ears small and set wide, which is what separates the
        # silhouette from a bear's
        d.ellipse([ex - er, ey - er, ex + er, ey + er], outline=INK + (255,), width=3)
        for sx in (-1, 1):
            d.ellipse([ex + sx * 22 - 8, ey - 30, ex + sx * 22 + 8, ey - 14],
                      fill=INK + (255,))
        d.ellipse([ex - 30, ey - 30, ex + 30, ey + 16], fill=INK + (255,))
        d.ellipse([ex - 17, ey - 6, ex + 17, ey + 15], fill=PAPER + (255,))
        d.ellipse([ex - 5, ey - 5, ex + 5, ey + 3], fill=INK + (255,))
        for sx in (-1, 1):
            d.ellipse([ex + sx * 13 - 4, ey - 18, ex + sx * 13 + 4, ey - 10],
                      fill=PAPER + (255,))
    return tmp


def build_label(dst=None, aged=True):
    """RGBA: the paper labels. Alpha is coverage, so 0 is bare glass."""
    # RGB is paper everywhere, only alpha carries coverage: leaving it black off
    # the label drags dark fringes into the edges once Unity mips it
    img = Image.new("RGBA", (SIZE, SIZE), PAPER + (0,))
    d = ImageDraw.Draw(img)
    d._image = img

    # --- label paper, full bands: a real label wraps the bottle ---
    body_band = B.get("body", BODY_LABEL)
    bands = [body_band] + ([NECK_LABEL] if B["neck"] else [])
    for (v0, v1) in bands:
        d.rectangle([0, v_to_y(v1), SIZE, v_to_y(v0)], fill=PAPER + (255,))

    # torn/scuffed edges, strongest on the body label
    edge = Image.new("L", (SIZE, SIZE), 0)
    ed = ImageDraw.Draw(edge)
    for (v0, v1), bite in zip(bands, (9, 5)):
        for v, sgn in ((v0, 1), (v1, -1)):
            y = v_to_y(v)
            for x in range(0, SIZE, 7):
                h = int(rng.integers(0, bite))
                ya, yb = sorted((y, y + sgn * h))
                ed.rectangle([x, ya, x + 7, yb], fill=255)
    edge = wrap_blur(edge, 1.0)
    img.putalpha(Image.fromarray(
        np.clip(np.asarray(img.getchannel("A"), np.int16)
                - np.asarray(edge, np.int16), 0, 255).astype(np.uint8), "L"))

    # a FRONT label rather than a band: the paper stops at the sides too
    if "paper_u" in B:
        u0, u1 = B["paper_u"]
        xs = (np.arange(SIZE) + 0.5) / SIZE
        um = np.clip((xs - u0) * SIZE / 3.0, 0, 1) * np.clip((u1 - xs) * SIZE / 3.0, 0, 1)
        a0 = np.asarray(img.getchannel("A"), np.float32)
        yt, yb = v_to_y(body_band[1]), v_to_y(body_band[0])
        a0[yt - 12:yb + 12] *= um[None, :]
        img.putalpha(Image.fromarray(a0.astype(np.uint8), "L"))

    # --- body label artwork, centred on the front (u 0.5) ---
    cx = SIZE // 2
    top, bot = v_to_y(body_band[1]), v_to_y(body_band[0])
    fh = B.get("front_half", FRONT_HALF)
    # a narrower front than the beer's scales the arc and the emblem with it
    kh = min(1.0, fh / float(FRONT_HALF))
    # The artwork below is placed at FIXED offsets from the TOP while the foot is
    # placed from the BOTTOM, so on any band shorter than the one they were spaced
    # against the two walk into each other and print on top of one another - and
    # silently, because nothing here measures. Scale the offsets by how tall this
    # band actually is. 389 px is the beer band they were tuned on and the ratio is
    # capped at 1, so every label at or above that height is untouched and only a
    # shorter one compresses.
    kv = min(1.0, (bot - top) / 389.0)

    d.rectangle([cx - fh, top + 18, cx + fh, bot - 18], outline=INK + (255,), width=5)
    d.rectangle([cx - fh + 11, top + 29, cx + fh - 11, bot - 29], outline=ink(0.38), width=2)

    arc_text(d, B["arc"], cx, top + int(212 * kv), int(150 * kh),
             font("IBMPlexSerif-Bold.ttf", int(34 * max(kh, 0.7))), INK + (255,), 82)

    ex, ey = cx, top + int(148 * kv)
    em = draw_emblem(B["emblem"])
    if kh < 1.0:
        em = em.resize((int(em.width * kh), int(em.height * kh)), Image.LANCZOS)
    img.paste(em, (ex - em.width // 2, ey - em.height // 2))
    for k, yy in enumerate((ey + 20 * kh, ey + 30 * kh)):
        pts = [(ex - 32 * kh + i * 4 * kh, yy + 3.5 * kh * np.sin(i * 0.55 + k * 1.6)) for i in range(17)]
        d.line(pts, fill=ACCENT + (255,), width=2)
    # the title is set to the frame, not to a fixed size: a wider name than the
    # first three happened to be runs straight over the border and onto bare glass
    px = 52
    f_big = font("IBMPlexSerif-Bold.ttf", px)
    while px > 30 and d.textlength(B["title"], font=f_big) > 2 * (fh - 11):
        px -= 1
        f_big = font("IBMPlexSerif-Bold.ttf", px)
    d.text((cx, top + int(268 * kv)), B["title"], font=f_big, fill=INK + (255,), anchor="mm")

    d.line([cx - fh + 40, top + int(302 * kv), cx + fh - 40, top + int(302 * kv)], fill=ACCENT + (255,), width=3)
    for text, yy, tone in ((B["sub"], top + int(326 * kv), 0.12), (B["foot"], bot - int(40 * kv), 0.28)):
        px = 20
        f_sm = font("IBMPlexSerif-Medium.ttf", px)
        while px > 11 and d.textlength(text, font=f_sm) > 2 * (fh - 16):
            px -= 1
            f_sm = font("IBMPlexSerif-Medium.ttf", px)
        d.text((cx, yy), text, font=f_sm, fill=ink(tone), anchor="mm")

    # --- neck band, if this bottle carries one ---
    if B["neck"]:
        ntop, nbot = v_to_y(NECK_LABEL[1]), v_to_y(NECK_LABEL[0])
        d.rectangle([0, ntop + 10, SIZE, ntop + 15], fill=ACCENT + (255,))
        d.rectangle([0, nbot - 15, SIZE, nbot - 10], fill=ACCENT + (255,))
        f_nk = font("IBMPlexSerif-SemiBold.ttf", 24)
        for rep in range(4):
            d.text((SIZE * (rep + 0.5) / 4.0, (ntop + nbot) // 2),
                   B["neck"], font=f_nk, fill=ink(0.08), anchor="mm")

    # --- ageing: grain, staining, rubbed print, torn paper ---
    rgb = np.asarray(img.convert("RGB"), np.float32)
    a = np.asarray(img.getchannel("A"), np.float32) / 255.0
    if aged:
        rgb, a = age_label(rgb, a, top, bot, B.get("damage", 0.6), B.get("tear", 0.0), rng)

    out = np.dstack([rgb, a * 255.0]).astype(np.uint8)
    Image.fromarray(out, "RGBA").save(
        dst or os.path.join(OUT, "Bottle Label%s.png" % B["suffix"]))
    return np.asarray(Image.fromarray(out, "RGBA").getchannel("A"), np.float32) / 255.0


def band(vv, v0, v1, soft=0.012):
    """1 inside the v band, eased at both edges."""
    up = np.clip((vv - v0) / soft, 0, 1)
    dn = np.clip((v1 - vv) / soft, 0, 1)
    return (up * up * (3 - 2 * up)) * (dn * dn * (3 - 2 * dn))


def pattern_height(kind, P, uu, vv):
    """Relief of one moulded pattern as a height field over the unwrap.

    uu wraps (a whole turn is 1), vv runs base to top. Everything is counted in
    whole numbers round the bottle so the pattern meets itself at the seam."""
    v0, v1 = P["v"]
    m = band(vv, v0, v1)
    if kind == "flutes":
        h = 0.5 + 0.5 * np.cos(2 * np.pi * uu * P["n"])
    elif kind == "rings":
        h = 0.5 + 0.5 * np.cos(2 * np.pi * (vv - v0) / (v1 - v0) * P["n"])
    elif kind in ("dots", "scales"):
        nu, rows = P["nu"], P["rows"]
        pv = (v1 - v0) / rows
        k = np.floor((vv - v0) / pv)
        off = np.where(np.mod(k, 2) == 1, 0.5 / nu, 0.0)
        cu = (np.floor((uu - off) * nu) + 0.5) / nu + off
        du = (uu - cu) * nu
        fv = (vv - v0) / pv - k
        if kind == "dots":
            d2 = du * du + (fv - 0.5) ** 2
            rd = P.get("rd", 0.4)
            h = np.sqrt(np.clip(1 - d2 / (rd * rd), 0, 1))
        else:
            # each scale hangs from the top of its cell, a half disc over the row
            # below, so the staggered rows overlap the way fish scales do
            d2 = du * du + (1 - fv) ** 2
            h = np.sqrt(np.clip(1 - d2 / 0.30, 0, 1))
    elif kind == "quilt":
        nu, nv = P["nu"], P["nv"]
        t = (vv - v0) / (v1 - v0)
        a = uu * nu + t * nv
        b = uu * nu - t * nv
        da = 1 - np.abs(np.mod(a, 1.0) - 0.5) * 2
        db = 1 - np.abs(np.mod(b, 1.0) - 0.5) * 2
        h = np.sqrt(np.clip(np.minimum(da, db), 0, 1))
        if "panel" in P:
            # a plain recessed panel on the front, where a label would go
            u0, u1, pv0, pv1 = P["panel"]
            pm = band(uu, u0, u1, 0.01) * band(vv, pv0, pv1, 0.01)
            h = h * (1 - pm) + 0.25 * pm
    else:
        raise ValueError(kind)
    return h * m * P.get("amp", 1.0)


def build_shape_normal(key):
    """Normal map for a BottleShapeGen shape: seams, waviness, scratches and the
    moulded pattern, no paper step. Writes Bottle Glass Normal <key>.png."""
    S = SHAPES[key]
    h = np.zeros((SIZE, SIZE), np.float32)
    x = np.arange(SIZE)
    for u in (0.25, 0.75):
        d = np.minimum(np.abs(x - u * SIZE), SIZE - np.abs(x - u * SIZE))
        h += np.exp(-(d / 3.0) ** 2)[None, :] * 0.6
    wav = Image.fromarray(
        np.clip(rng.normal(0, 1, (SIZE, SIZE)) * 255, 0, 255).astype(np.uint8), "L")
    h += (np.asarray(wrap_blur(wav, 22.0), np.float32) / 255.0 - 0.5) * 0.9
    h -= scratch_field(SIZE) * 0.22
    vv, uu = np.mgrid[0:SIZE, 0:SIZE].astype(np.float32)
    uu = (uu + 0.5) / SIZE
    vv = 1.0 - (vv + 0.5) / SIZE
    for kind, P in S["patterns"]:
        h += pattern_height(kind, P, uu, vv).astype(np.float32)
    h = np.asarray(wrap_blur(
        Image.fromarray(np.clip(h * 60 + 128, 0, 255).astype(np.uint8), "L"), 1.2),
        np.float32) / 60.0
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 0.5
    dy = (np.vstack([h[1:], h[-1:]]) - np.vstack([h[:1], h[:-1]])) * 0.5
    n = np.dstack([-dx * 4.0, dy * 4.0, np.ones_like(h)])
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    Image.fromarray(((n * 0.5 + 0.5) * 255).astype(np.uint8), "RGB").save(
        os.path.join(OUT, "Bottle Glass Normal %s.png" % key))
    none = os.path.join(OUT, "Bottle Label None.png")
    if not os.path.exists(none):
        Image.new("RGBA", (4, 4), PAPER + (0,)).save(none)
    print("wrote Bottle Glass Normal %s.png" % key)


def build_normal(label_alpha, dst=None, shape=None):
    """Mould seams, the step where the paper sits, and glass waviness. On a shape,
    the shape's moulded pattern under the paper instead of the longneck's rings."""
    h = np.zeros((SIZE, SIZE), np.float32)
    x = np.arange(SIZE)

    # two mould seams running the full height, at the sides (u 0.25 / 0.75)
    for u in (0.25, 0.75):
        d = np.minimum(np.abs(x - u * SIZE), SIZE - np.abs(x - u * SIZE))
        h += np.exp(-(d / 3.0) ** 2)[None, :] * 0.85

    if shape is None:
        # heel ring and the ring under the neck
        yy = np.arange(SIZE)[:, None]
        for v, amp, wdt in ((HEEL_V, 0.7, 5.0), (NECK_RING, 0.55, 4.0)):
            h += np.exp(-((yy - v_to_y(v)) / wdt) ** 2) * amp
    else:
        vv, uu = np.mgrid[0:SIZE, 0:SIZE].astype(np.float32)
        uu = (uu + 0.5) / SIZE
        vv = 1.0 - (vv + 0.5) / SIZE
        for kind, P in SHAPES[shape]["patterns"]:
            h += pattern_height(kind, P, uu, vv).astype(np.float32) * (1.0 - label_alpha)

    # glass is not optically flat: slow waviness, wrapped
    wav = Image.fromarray(
        np.clip(rng.normal(0, 1, (SIZE, SIZE)) * 255, 0, 255).astype(np.uint8), "L")
    h += (np.asarray(wrap_blur(wav, 22.0), np.float32) / 255.0 - 0.5) * 0.9

    # scuffs are grooves, so they go in the HEIGHT and get a correct normal for
    # free; a scratch faked as a bright mask lights the same from every direction.
    # Kept shallow: a groove this fine on glass is a hairline, and at any depth
    # that reads clearly in a screenshot it looks like the bottle has been keyed.
    h -= scratch_field(SIZE) * 0.22

    # the paper sits proud of the glass
    h += label_alpha * 0.55

    h = np.asarray(wrap_blur(
        Image.fromarray(np.clip(h * 60 + 128, 0, 255).astype(np.uint8), "L"), 1.2),
        np.float32) / 60.0

    # wrap in X, clamp in Y
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 0.5
    dy = (np.vstack([h[1:], h[-1:]]) - np.vstack([h[:1], h[:-1]])) * 0.5
    n = np.dstack([-dx * 4.0, dy * 4.0, np.ones_like(h)])
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    Image.fromarray(((n * 0.5 + 0.5) * 255).astype(np.uint8), "RGB").save(
        dst or os.path.join(OUT, "Bottle Glass Normal%s.png" % B["suffix"]))


def label_from_image(src, suffix, damage, tear):
    """--from: age a label painted by hand and derive its normal map.

    src is an RGBA PNG on the bottle's unwrap (u once round the bottle, v base
    to lip; the template shows the bands). Alpha is coverage: leave it 0 where
    there is no paper. Any size is resampled to the working size."""
    img = Image.open(src).convert("RGBA")
    if img.size != (SIZE, SIZE):
        img = img.resize((SIZE, SIZE), Image.LANCZOS)
    rgb = np.asarray(img.convert("RGB"), np.float32)
    a = np.asarray(img.getchannel("A"), np.float32) / 255.0
    rows = np.where(a.max(axis=1) > 0.5)[0]
    top, bot = (int(rows.min()), int(rows.max())) if len(rows) else (0, SIZE - 1)
    if damage > 0.0 or tear > 0.0:
        rgb, a = age_label(rgb, a, top, bot, damage, tear, np.random.default_rng(20260915))
    out = np.dstack([rgb, a * 255.0]).astype(np.uint8)
    Image.fromarray(out, "RGBA").save(os.path.join(OUT, "Bottle Label%s.png" % suffix))
    build_normal(a, os.path.join(OUT, "Bottle Glass Normal%s.png" % suffix))
    print("wrote Bottle Label%s.png, Bottle Glass Normal%s.png from %s"
          % (suffix, suffix, os.path.basename(src)))


def write_template():
    """--template: an OpenRaster file GIMP opens with layers, for hand-made labels.

    Layers, top to bottom: the guides (bands, the front-facing third, the mould
    seams and rings), a clean Moonwater label to trace or replace (hidden), the
    empty paper bands to paint on, and a bare-glass backdrop. Paint on the paper
    bands or on a shape of your own, hide the guides and the backdrop, export
    the flattened image as RGBA PNG, then run --from on it."""
    apply_brand(BRANDS[0])
    clean_path = os.path.join(OUT, "_template_clean.png")
    build_label(clean_path, aged=False)
    clean = Image.open(clean_path).convert("RGBA")
    os.remove(clean_path)

    bands = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    bd = ImageDraw.Draw(bands)
    for (v0, v1) in (BODY_LABEL, NECK_LABEL):
        bd.rectangle([0, v_to_y(v1), SIZE, v_to_y(v0)], fill=(236, 226, 200, 255))

    guides = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    gd = ImageDraw.Draw(guides)
    fnt = font("IBMPlexSerif-Medium.ttf", 22)
    for name, (v0, v1), col in (("BODY LABEL (beer)", BODY_LABEL, (40, 110, 220, 255)),
                                ("NECK LABEL (beer)", NECK_LABEL, (40, 110, 220, 255)),
                                ("BODY LABEL (wine)", (0.09, 0.52), (220, 120, 40, 255))):
        y0, y1 = v_to_y(v1), v_to_y(v0)
        gd.rectangle([0, y0, SIZE - 1, y1], outline=col, width=3)
        gd.text((12, y0 + 6), "%s  v %.2f to %.2f" % (name, v0, v1), font=fnt, fill=col)
    cx = SIZE // 2
    gd.rectangle([cx - FRONT_HALF, 0, cx + FRONT_HALF, SIZE - 1], outline=(40, 180, 90, 255), width=2)
    gd.text((cx - FRONT_HALF + 8, 8), "FRONT (faces the viewer, u 0.5)", font=fnt, fill=(40, 180, 90, 255))
    for u in (0.25, 0.75):
        gd.line([u * SIZE, 0, u * SIZE, SIZE - 1], fill=(200, 60, 200, 255), width=2)
        gd.text((u * SIZE + 6, 40), "mould seam", font=fnt, fill=(200, 60, 200, 255))
    for v, nm in ((HEEL_V, "heel ring"), (NECK_RING, "neck ring")):
        gd.line([0, v_to_y(v), SIZE - 1, v_to_y(v)], fill=(200, 160, 40, 255), width=2)
        gd.text((12, v_to_y(v) - 28), nm, font=fnt, fill=(200, 160, 40, 255))
    gd.text((12, SIZE - 60), "u: 0 to 1 is once round the bottle (wraps, seam at the back). "
            "v: 0 = base, 1 = lip. Alpha = paper coverage.", font=fnt, fill=(255, 255, 255, 255))

    glass = Image.new("RGBA", (SIZE, SIZE), (70, 60, 50, 255))

    dst = os.path.join(OUT, "Bottle Label Template.ora")
    layers = [("Guides (hide before export)", guides, "visible"),
              ("Sample label (Moonwater, clean)", clean, "hidden"),
              ("Paper bands (paint here)", bands, "visible"),
              ("Bare glass (hide before export)", glass, "visible")]
    with zipfile.ZipFile(dst, "w") as z:
        z.writestr(zipfile.ZipInfo("mimetype"), "image/openraster", compress_type=zipfile.ZIP_STORED)
        stack = ['<?xml version="1.0" encoding="UTF-8"?>',
                 '<image version="0.0.3" w="%d" h="%d" xres="72" yres="72">' % (SIZE, SIZE),
                 "<stack>"]
        for i, (name, im, vis) in enumerate(layers):
            buf = io.BytesIO()
            im.save(buf, "PNG")
            z.writestr("data/layer%d.png" % i, buf.getvalue(), compress_type=zipfile.ZIP_DEFLATED)
            stack.append('<layer name="%s" src="data/layer%d.png" visibility="%s" opacity="1.0" x="0" y="0"/>'
                         % (name, i, vis))
        stack += ["</stack>", "</image>"]
        z.writestr("stack.xml", "\n".join(stack), compress_type=zipfile.ZIP_DEFLATED)
        merged = Image.alpha_composite(Image.alpha_composite(glass, bands), guides)
        buf = io.BytesIO()
        merged.save(buf, "PNG")
        z.writestr("mergedimage.png", buf.getvalue(), compress_type=zipfile.ZIP_DEFLATED)
        buf = io.BytesIO()
        merged.resize((256, 256), Image.LANCZOS).save(buf, "PNG")
        z.writestr("Thumbnails/thumbnail.png", buf.getvalue(), compress_type=zipfile.ZIP_DEFLATED)
    print("wrote %s" % os.path.basename(dst))


def build_foil_normal():
    """Wrinkle normal for the foil neck wrap. Creases run VERTICALLY, so the noise is
    generated at a low row count and stretched: that elongates it along y without the
    smearing a directional blur would give. Wraps in x like everything on the
    cylindrical projection."""
    # own stream: the shared maps must not move when a brand is added to BRANDS
    rng = np.random.default_rng(20260912)
    W = H = 512
    coarse = rng.normal(0.0, 1.0, (max(H // 22, 4), W))
    img = Image.fromarray(np.clip(coarse * 45 + 128, 0, 255).astype(np.uint8), "L")
    img = img.resize((W, H), Image.BICUBIC)
    h = np.asarray(wrap_blur(img, 1.3), np.float32) - 128.0

    fine = rng.normal(0.0, 1.0, (max(H // 6, 4), W))
    fimg = Image.fromarray(np.clip(fine * 45 + 128, 0, 255).astype(np.uint8), "L")
    fimg = fimg.resize((W, H), Image.BICUBIC)
    h += (np.asarray(wrap_blur(fimg, 0.9), np.float32) - 128.0) * 0.45

    h /= 70.0
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 0.5
    dy = (np.vstack([h[1:], h[-1:]]) - np.vstack([h[:1], h[:-1]])) * 0.5
    n = np.dstack([-dx * 9.0, dy * 3.0, np.ones_like(h)])
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    Image.fromarray(((n * 0.5 + 0.5) * 255).astype(np.uint8), "RGB").save(
        os.path.join(OUT, "Bottle Foil Normal.png"))


def build_wear():
    """R = grime, G = wipe smudges (scatter transmission), B = scratches (glint)."""
    rng = np.random.default_rng(20260913)
    s = WEAR_SIZE
    base = Image.fromarray(
        np.clip(rng.normal(0, 1, (s, s)) * 255, 0, 255).astype(np.uint8), "L")
    grime = np.asarray(wrap_blur(base, 9.0), np.float32) / 255.0
    grime = np.clip((grime - 0.40) * 3.4, 0, 1) * 0.95

    # dirt collects at the heel and thins out up the bottle
    v = 1.0 - np.arange(s, dtype=np.float32) / s     # row 0 is the lip
    grime += np.clip(1.0 - v / 0.22, 0, 1)[:, None] * 0.45

    # handling scuffs across the widest part of the body
    sc = Image.new("L", (s, s), 0)
    sd = ImageDraw.Draw(sc)
    for _ in range(90):
        cxp = rng.integers(0, s)
        cyp = int(s * (1.0 - rng.uniform(0.08, 0.55)))
        ln = rng.integers(6, 34)
        sd.line([cxp, cyp, cxp + ln, cyp + rng.integers(-4, 4)],
                fill=int(rng.integers(120, 255)), width=1)
    grime += np.asarray(wrap_blur(sc, 1.4), np.float32) / 255.0 * 0.8

    # --- G: smudges. Hands SMEAR, they do not spot. The first attempt drew
    # elliptical pads with concentric ridges, which is a textbook fingerprint and
    # reads as mould the moment it is scattered over a bottle: round, blotchy,
    # ringed. What actually marks glass is a wipe, so this is noise dragged along
    # one axis and then masked into soft patches, low contrast, no closed rings.
    yy, xx = np.mgrid[0:s, 0:s].astype(np.float32)
    smudge = np.zeros((s, s), np.float32)
    fields = (smear(s, False, 4411), smear(s, True, 9902))   # down-wipe, round-wipe

    for _ in range(34):
        cxp, cyp = rng.uniform(0, s), s * (1.0 - rng.uniform(0.08, 0.68))
        vertical = rng.random() < 0.6
        ra = rng.uniform(14, 30) if vertical else rng.uniform(40, 90)
        rb = rng.uniform(40, 95) if vertical else rng.uniform(12, 26)
        dxp = np.abs(xx - cxp); dxp = np.minimum(dxp, s - dxp)     # wrap in u
        d = np.sqrt((dxp / ra) ** 2 + ((yy - cyp) / rb) ** 2)
        # The patch BOUNDS the wipe, it does not draw it. The old form added a
        # 0.42 floor, so the ellipse itself came through wherever the dragged
        # noise was weak - which is why the map read as a scatter of soft pills
        # instead of as smears. Multiplying instead means the only thing with an
        # edge is the wipe; the patch just says where a hand went.
        patch = np.clip(1.0 - d, 0, 1) ** 1.2
        f = fields[0] if vertical else fields[1]
        # and the dragged noise is pushed to streaks first, or a patch of it is
        # just a soft cloud with a soft edge, which is the same blob again
        streak = np.clip((f - 0.42) * 2.6, 0, 1)
        smudge = np.maximum(smudge, patch * streak * rng.uniform(0.7, 1.0))

    # a thin greasy film over the grip band, so the marks sit in something
    band = np.clip(1.0 - np.abs((1.0 - yy / s) - 0.36) / 0.30, 0, 1) ** 1.5
    # same rule for the grip film: a floor here lays a solid belt round the bottle
    smudge = np.maximum(smudge, band * np.clip((fields[0] - 0.35) * 2.0, 0, 1) * 0.5)
    smudge = np.asarray(wrap_blur(
        Image.fromarray((np.clip(smudge, 0, 1) * 255).astype(np.uint8), "L"), 2.2),
        np.float32) / 255.0

    # --- B: the scratch mask, the same field the normal map grooved ---
    scr = np.asarray(Image.fromarray(
        (scratch_field(SIZE) * 255).astype(np.uint8), "L").resize((s, s),
        Image.BILINEAR), np.float32) / 255.0

    rgb = np.dstack([np.clip(grime, 0, 1), smudge, scr])
    Image.fromarray((rgb * 255).astype(np.uint8), "RGB").save(
        os.path.join(OUT, "Bottle Glass Wear.png"))


if __name__ == "__main__":
    # optional suffix filter on the command line ("Worn", " Wine Worn") writes only
    # those brands and leaves the shared maps alone.
    #   --template                writes Bottle Label Template.ora for GIMP
    #   --from LABEL.png --suffix " Name" [--damage 0.85] [--tear 0.6]
    #                             ages a hand-painted label and derives its normal
    import sys
    args = sys.argv[1:]
    if "--template" in args:
        write_template()
        sys.exit(0)
    if "--shape" in args:
        # --shape Gourd Spire ...   or   --shape all
        keys = [a for a in args[args.index("--shape") + 1:] if not a.startswith("--")]
        if not keys or keys == ["all"]:
            keys = list(SHAPES)
        for k in keys:
            build_shape_normal(k)
        sys.exit(0)
    if "--from" in args:
        src = args[args.index("--from") + 1]
        suffix = args[args.index("--suffix") + 1] if "--suffix" in args else " Custom"
        damage = float(args[args.index("--damage") + 1]) if "--damage" in args else 0.0
        tear = float(args[args.index("--tear") + 1]) if "--tear" in args else 0.0
        label_from_image(src, suffix, damage, tear)
        sys.exit(0)
    only = [a.strip().lower() for a in args]
    for brand in BRANDS:
        if only and brand["suffix"].strip().lower() not in only:
            continue
        apply_brand(brand)
        build_normal(build_label(), shape=brand.get("shape"))
        print("wrote Bottle Label%s.png, Bottle Glass Normal%s.png"
              % (brand["suffix"], brand["suffix"]))
    if not only:
        # the foil and the grime are brand-independent, so they are written once
        build_foil_normal()
        build_wear()
        print("wrote Bottle Foil Normal.png, Bottle Glass Wear.png")
