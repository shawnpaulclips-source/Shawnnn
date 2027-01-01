"""Bakes the tiling noise and silhouette masks the gore shaders sample.

Run: python3 make_textures.py   (needs numpy and Pillow; writes ../textures)
"""
from pathlib import Path
import numpy as np
from PIL import Image

OUT = Path(__file__).resolve().parent.parent / "textures"
N = 512
rng = np.random.default_rng(1986)


def perlin(cells):
    a = rng.uniform(0, 2 * np.pi, (cells, cells))
    g = np.stack([np.cos(a), np.sin(a)], -1)
    t = np.arange(N) * cells / N
    i = t.astype(int)
    f = t - i
    s = f * f * f * (f * (f * 6 - 15) + 10)
    fy, fx = np.meshgrid(f, f, indexing="ij")
    sy, sx = np.meshgrid(s, s, indexing="ij")
    iy, ix = np.meshgrid(i, i, indexing="ij")

    def corner(dy, dx):
        v = g[(iy + dy) % cells, (ix + dx) % cells]
        return v[..., 0] * (fx - dx) + v[..., 1] * (fy - dy)

    top = corner(0, 0) * (1 - sx) + corner(0, 1) * sx
    bot = corner(1, 0) * (1 - sx) + corner(1, 1) * sx
    return top * (1 - sy) + bot * sy


def worley(cells):
    """Distance to the nearest and second-nearest jittered point, tiling."""
    p = rng.uniform(0.1, 0.9, (cells, cells, 2))
    t = np.arange(N) * cells / N
    y, x = np.meshgrid(t, t, indexing="ij")
    iy, ix = y.astype(int), x.astype(int)
    d1 = np.full((N, N), 9.0)
    d2 = d1.copy()
    for dy in (-1, 0, 1):
        for dx in (-1, 0, 1):
            q = p[(iy + dy) % cells, (ix + dx) % cells]
            d = np.hypot(ix + dx + q[..., 0] - x, iy + dy + q[..., 1] - y)
            d2 = np.where(d < d1, d1, np.minimum(d2, d))
            d1 = np.minimum(d1, d)
    return d1, d2


def norm(a):
    lo, hi = np.percentile(a, [0.5, 99.5])
    return np.clip((a - lo) / (hi - lo), 0, 1)


def save(name, arr):
    Image.fromarray((np.clip(arr, 0, 1) * 255 + 0.5).astype(np.uint8)).save(OUT / name)


def silhouettes():
    """Three people caught by the flash: running, arms up, carrying a bag."""
    w = h = 256
    y, x = np.mgrid[0:h, 0:w] / h
    poses = [
        [(.50, .15, .50, .15, .062), (.50, .27, .47, .52, .078), (.50, .28, .66, .36, .03), (.66, .36, .72, .26, .024),
         (.49, .28, .34, .38, .03), (.34, .38, .30, .50, .024), (.47, .54, .62, .70, .042), (.62, .70, .58, .93, .03),
         (.46, .54, .38, .74, .042), (.38, .74, .20, .82, .03)],
        [(.50, .20, .50, .20, .062), (.50, .32, .50, .56, .082), (.45, .32, .34, .22, .03), (.34, .22, .38, .07, .024),
         (.55, .32, .66, .22, .03), (.66, .22, .61, .07, .024), (.47, .58, .44, .95, .038), (.54, .58, .57, .95, .038)],
        [(.48, .14, .48, .14, .062), (.49, .27, .52, .53, .082), (.47, .28, .40, .46, .03), (.40, .46, .46, .58, .024),
         (.53, .28, .62, .44, .03), (.62, .44, .66, .60, .024), (.50, .56, .44, .95, .04), (.55, .56, .62, .95, .04),
         (.67, .64, .67, .76, .065)],
    ]
    sheet = []
    for pose in poses:
        d = np.full((h, w), 9.0)
        for ax, ay, bx, by, r in pose:
            ab = np.array([bx - ax, by - ay])
            t = np.clip(((x - ax) * ab[0] + (y - ay) * ab[1]) / max(ab @ ab, 1e-6), 0, 1)
            e = np.hypot(x - ax - t * ab[0], y - ay - t * ab[1]) - r
            k = np.clip(0.5 + 0.5 * (d - e) / 0.03, 0, 1)
            d = d * (1 - k) + e * k - 0.03 * k * (1 - k)
        sheet.append(np.clip(0.5 - d * 70, 0, 1))
    Image.fromarray((np.hstack(sheet) * 255).astype(np.uint8)).save(OUT / "people.png")


OUT.mkdir(exist_ok=True)
fbm = sum(perlin(4 * 2**o) * 0.55**o for o in range(6))
fine = sum(perlin(32 * 2**o) * 0.6**o for o in range(4))
d1, d2 = worley(12)
ridge = 1 - np.abs(perlin(6) + 0.45 * perlin(12) + 0.2 * perlin(24)) * 4
# R soft clouds, G cell distance (0 at a cell centre), B fine grain, A thin branching lines
save("gore_noise.png", np.stack([norm(fbm), norm(d1), norm(fine), np.clip(ridge, 0, 1) ** 2], -1))
# R crack width: 0 on the crack, used by corrosion, char and embers
save("gore_cracks.png", norm(d2 - d1))
silhouettes()
