"""
Regenerates Liquid Bubbles.png, the shared detail map for the pour and the head.

  R = bubble COVERAGE: flat-topped discs, so the shader's 4c(1-c) rim lands at
      the silhouette instead of smearing across the whole disc
  G = foam curd: a real photographed foam, see FOAM_URL below
  B, A = the bubble's sphere NORMAL, x and y (0.5 = flat): linear across each
      disc, so bilinear magnification hands it back exactly. It used to be a
      hemisphere height differenced in the shader, which faceted per texel.

Also writes Liquid Wall Bubbles.png for the pour's wall bubbles: the same discs
with R coverage, G a random release PHASE per bubble, B and A the normal. The
phase has to be per bubble; taken from a smooth field of the wall it wrapped along
that field's iso-lines and drew contour lines across the pour.

Why it was regenerated: the original had a dominant feature size of 170 px in a
512 px tile, about three blobs across the whole texture. A tile with three features
in it cannot be tiled without the repeat being obvious, and at the scales the foam
uses it lattices into a visible quilt, worst on a bottle lying down where the head
is widest. No shader trick fixes that; the fix is feature DENSITY at the source.
Both channels are periodic, so the tile is seamless in both axes.

Both maps import UNCOMPRESSED (the .meta files carry it). Coverage, phase and the
normal ramps are read back exactly by design; BC7 requantises them in 4x4 blocks and
the wall bubbles came out with ragged rims, jagged glints and a blocky fade-in.

Run: python LiquidBubblesGen.py
Developed by Cyrie.
"""
import io
import os
import urllib.request
import zipfile
import numpy as np
from PIL import Image

SIZE = 1024
FOAM_SIZE = 1024

# ambientCG "Foam 003", CC0 (public domain, no attribution required, commercial
# use allowed). Sea foam: dense bubble structure, which is what a head needs, but
# photographed over dark water, so its holes are BLACK. Those holes are water, not
# crevices, and left alone they make a head look like mould on a puddle. The remap
# below lifts them into mid-tone so the result reads as a dense head all the way
# through, and then matches the mean and spread the shader was tuned against.
FOAM_URL = "https://ambientcg.com/get?file=Foam003_2K-JPG.zip"
FOAM_MEMBER = "Foam003_2K-JPG_Displacement.jpg"
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "Liquid Bubbles.png")
OUT_WALL = os.path.join(os.path.dirname(os.path.abspath(__file__)), "Liquid Wall Bubbles.png")


def vnoise(size, freq, rng):
    """Periodic value noise: the lattice wraps, so the tile is seamless."""
    g = rng.random((freq, freq))
    t = np.linspace(0, freq, size, endpoint=False)
    i = np.floor(t).astype(int) % freq
    j = (i + 1) % freq
    f = t - np.floor(t)
    f = f * f * (3 - 2 * f)
    A = g[i][:, i] * (1 - f)[None, :] + g[i][:, j] * f[None, :]
    B = g[j][:, i] * (1 - f)[None, :] + g[j][:, j] * f[None, :]
    return A * (1 - f)[:, None] + B * f[:, None]


def fbm(size, freqs, rng):
    out = np.zeros((size, size))
    amp = 1.0
    tot = 0.0
    for fr in freqs:
        out += vnoise(size, fr, rng) * amp
        tot += amp
        amp *= 0.55
    return out / tot


def worley(size, count, rng, jitter=1.0):
    """Wrapped Worley in BOTH axes (this tile repeats every way the shader
    projects it): returns the distances to the nearest three sites, F1..F3, and
    the id of the nearest. Sites are a jittered grid rather than pure random, so
    cell sizes vary without the field collapsing into a few huge cells and a
    dust of tiny ones."""
    n = int(round(np.sqrt(count)))
    cell = size / n
    gy, gx = np.mgrid[0:n, 0:n].astype(np.float64)
    px = (gx + 0.5 + (rng.random((n, n)) - 0.5) * jitter) * cell
    py = (gy + 0.5 + (rng.random((n, n)) - 0.5) * jitter) * cell
    pts = np.stack([px.ravel(), py.ravel()], 1)
    ids = rng.random(len(pts))
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float64)
    f1 = np.full((size, size), 1e18); f2 = f1.copy(); f3 = f1.copy()
    cid = np.zeros((size, size))
    for (cx, cy), i in zip(pts, ids):
        dx = np.abs(xx - cx); dx = np.minimum(dx, size - dx)
        dy = np.abs(yy - cy); dy = np.minimum(dy, size - dy)
        d = dx * dx + dy * dy
        m3 = d < f3
        m2 = d < f2
        m1 = d < f1
        f3 = np.where(m3, np.where(m2, f2, d), f3)
        f2 = np.where(m2, np.where(m1, f1, d), f2)
        cid = np.where(m1, i, cid)
        f1 = np.where(m1, d, f1)
    return np.sqrt(f1), np.sqrt(f2), np.sqrt(f3), cid


def foam_curd(size, rng):
    """The head as a raft of packed BUBBLES.

    First attempt at this was a honeycomb: thin bright walls, dark interiors. It
    read as webbing - veins over black - because that is what bright lines over a
    dark field are, however physically the walls were placed. A head does not read
    by its walls. Every bubble is a bright convex BODY, brightest toward its own
    crown, and the seams between bubbles are the darker, thinner part where the
    pour shows through. So each Worley cell is a dome, 1 at its centre and falling
    to the cell edge, and the field is the raft of those domes packed together:
    round bubbles touching, size varying together because they grew together, a
    little darker in the gaps. The relief normal the shader builds from this then
    gives every bubble a lit side, which is the cue that says bubble at all.

    Some cells subdivide into a finer raft, whole cells at a time. Wrapped both
    axes. Not opaque: the gaps sit low enough that the volume lets the pour
    through between bubbles, and the wet term takes care of the drowned base."""
    def domes(f1, f2):
        t = f1 / np.maximum(0.5 * (f1 + f2), 1e-6)     # 0 at the site, 1 at the wall
        return np.sqrt(np.clip(1.0 - t * t, 0.0, 1.0))
    f1, f2, f3, cid = worley(size, 100, rng, jitter=0.9)
    coarse = domes(f1, f2)
    g1, g2, g3, cid2 = worley(size, 900, rng, jitter=0.9)
    fine = domes(g1, g2)
    subdiv = np.clip((cid - 0.55) * 10.0, 0, 1)          # ~45% of cells, whole cells
    dome = coarse * (1.0 - subdiv) + fine * subdiv
    # gaps a little open, centres bright, each bubble its own brightness
    g = 0.22 + 0.78 * dome
    g += (cid * (1.0 - subdiv) + cid2 * subdiv - 0.5) * 0.10
    return np.clip(g, 0, 1)


def bubble_fields(size, count, rmin, rmax, rng):
    """Bubble coverage: flat top, fast edge, wrapped so they cross the seam.

    NOT a soft falloff. The shader finds a bubble's silhouette with 4c(1-c), and
    over a soft (1-d^2) blob that term spreads across the whole disc, lighting it
    evenly: the result reads as a speck of mould stuck to the glass rather than a
    sphere of gas. Keeping nearly all of the disc at 1 and falling in the last
    quarter puts the rim where a real shell actually turns edge-on."""
    cov = np.zeros((size, size))
    dome = np.zeros((size, size))
    # The shell's own normal, xy of the unit sphere cap: (dx, dy) / r, which is
    # LINEAR across the disc, so bilinear magnification reproduces it exactly.
    # Differencing a height field for it, in the shader, gave a normal that was
    # piecewise constant per texel (bilinear) or swelled once per texel
    # (Hermite), and close up the glint drew the texel grid as nested lines.
    # Of overlapping bubbles the front one (higher cap) owns the texel.
    nx = np.zeros((size, size))
    ny = np.zeros((size, size))
    # A release PHASE per bubble, constant over its disc. The wall's release
    # cycle used to take its phase from a smooth field of the wall, so the
    # phase wrapped along that field's iso-lines and every wrap drew a contour
    # of snapped, fading bubbles that crept across the pour. From its own
    # generator, so the layout above is untouched.
    phase = np.zeros((size, size))
    prng = np.random.default_rng(20260912)
    yy, xx = np.mgrid[0:size, 0:size]
    for _ in range(count):
        cx, cy = rng.random(2) * size
        r = rng.uniform(rmin, rmax)
        p = prng.random()
        dxs = xx - cx; dxs -= size * np.round(dxs / size)
        dys = yy - cy; dys -= size * np.round(dys / size)
        d = np.hypot(dxs, dys) / r
        cov = np.maximum(cov, np.clip((1.0 - d) * 4.0, 0.0, 1.0))
        h = np.sqrt(np.clip(1.0 - d * d, 0.0, 1.0))
        front = h > dome
        dome = np.where(front, h, dome)
        nx = np.where(front, dxs / r, nx)
        ny = np.where(front, -dys / r, ny)      # rows run down, v runs up
        phase = np.where(front, p, phase)
    return cov, dome, nx, ny, phase


def main():
    rng = np.random.default_rng(20260911)

    # G: the curd. The lowest octave is what decides whether the tile reads as a
    # repeat, so it has to be HIGH: 17 cycles puts a feature at about 30 px and
    # roughly 290 of them in the tile, against three in the original. Smoothstep
    # interpolation low-passes value noise, so the measured spectral peak lands
    # around half the lattice frequency; pick the lattice, then check the peak.
    curd = foam_curd(SIZE, rng)

    # R: carbonation, unchanged in character (sparse small bright dots)
    # R is COVERAGE, so it has to reach 1 inside a bubble. Normalising it to a
    # fixed mean instead (which is what this did) scales the peaks down as soon as
    # the profile covers more area: the flat-top discs came out topping at 0.41, and
    # a field that never reaches 1 can never silhouette, because 4c(1-c) needs both
    # ends. Density is set by how many discs there are, not by scaling the values.
    # the COUNT does not scale with resolution, only the radii do: scaling both
    # quadruples the coverage, which is how the carbonation went from 9 to 24
    # percent of the wall when this moved to 1024
    bub, dome, nx, ny, phase = bubble_fields(SIZE, 520, 3.2, 11.0, rng)
    bub = np.clip(bub, 0, 1)

    # R coverage, G curd, B and A the shell normal's x and y (0.5 = flat)
    rgba = np.stack([bub, curd, nx * 0.5 + 0.5, ny * 0.5 + 0.5], axis=-1)
    Image.fromarray((np.clip(rgba, 0, 1) * 255.0 + 0.5).astype(np.uint8), "RGBA").save(OUT)
    # the wall's own map: the same bubbles with their release phase in G
    wall = np.stack([bub, phase, nx * 0.5 + 0.5, ny * 0.5 + 0.5], axis=-1)
    Image.fromarray((np.clip(wall, 0, 1) * 255.0 + 0.5).astype(np.uint8), "RGBA").save(OUT_WALL)
    print("wrote %s" % os.path.basename(OUT_WALL))
    print("wrote %s  R mean %.3f  G mean %.3f std %.3f"
          % (os.path.basename(OUT), bub.mean(), curd.mean(), curd.std()))


if __name__ == "__main__":
    main()
