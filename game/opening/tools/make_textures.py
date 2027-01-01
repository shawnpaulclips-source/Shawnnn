"""Paints the tiling surface textures. Run: python make_textures.py ../textures   (needs numpy, pillow)"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image

OUT, N = Path(sys.argv[1]), 512
fy, fx = np.meshgrid(np.fft.fftfreq(N) * N, np.fft.fftfreq(N) * N, indexing="ij")
Y, X = np.mgrid[0:N, 0:N] / N


def noise(seed, power=1.6, lo=1, hi=200, stretch=(1, 1)):
    """Tiling noise, 0..1. Higher power is smoother."""
    f = np.hypot(fx * stretch[0], fy * stretch[1])
    amp = np.where((f >= lo) & (f <= hi), np.maximum(f, 1) ** -power, 0)
    n = np.fft.ifft2(np.fft.fft2(np.random.default_rng(seed).normal(size=(N, N))) * amp).real
    return np.clip((n - n.mean()) / (n.std() * 5) + .5, 0, 1)


def step(x, a, b):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def mix(a, b, t):
    return np.array(a) * (1 - t[..., None]) + np.array(b) * t[..., None]


def save(name, colour, height, depth):
    Image.fromarray((np.clip(colour, 0, 1) * 255).astype(np.uint8)).save(OUT / f"{name}.png")
    dx, dy = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * depth, (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * depth
    n = np.dstack([-dx, dy, np.ones_like(dx)])
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    Image.fromarray(((n * .5 + .5) * 255).astype(np.uint8)).save(OUT / f"{name}_n.png")


OUT.mkdir(exist_ok=True)
big, mid, fine = noise(1, 2.2, 1, 30), noise(2, 1.3, 4, 120), noise(3, .3, 40, 256)
cracks = 1 - step(np.abs(noise(4, 1.7, 2, 60) - .5), .0, .006)
save("concrete", mix((.47, .46, .43), (.38, .37, .335), step(big * .6 + mid * .4, .4, .65)) * (.8 + .4 * fine)[..., None] * (1 - .6 * cracks * step(big, .5, .6))[..., None], mid * .5 + fine * .3 - cracks * .4, 2)
save("asphalt", mix((.15, .15, .155), (.24, .235, .22), step(fine, .55, .8)) * (.7 + .6 * big)[..., None] * (1 - .6 * cracks)[..., None], fine - cracks, 2)
clods = noise(5, 1.0, 8, 200)
save("ash", mix((.34, .32, .29), (.15, .135, .12), step(mid, .45, .62)) * (.75 + .5 * clods)[..., None], clods + mid, 3)
ridge = .5 + .5 * np.cos(X * 2 * np.pi * 16)
rust = step(noise(6, 1.8, 2, 90, (1, .35)), .64, .82)
save("corrugated", mix((.42, .44, .41), (.25, .12, .06), rust) * (.72 + .28 * ridge)[..., None] * (.85 + .3 * mid)[..., None], ridge, 9)
save("steel", mix((.5, .5, .48), (.24, .12, .065), step(noise(7, 1.5, 3, 160), .66, .78)) * (.85 + .3 * fine)[..., None], mid * .6 + fine * .2, 1.5)
board = np.floor(X * 6)
grain = noise(8, 1.1, 2, 250, (.12, 1.0)).T if False else noise(8, 1.1, 2, 250, (1.0, 14))
gap = step(np.abs((X * 6) % 1 - .5), .47, .495)
tone = np.random.default_rng(3).uniform(.75, 1.15, 6)[board.astype(int)]
save("wood", mix((.36, .25, .15), (.17, .11, .065), grain) * (tone * (1 - .85 * gap))[..., None], grain * .5 - gap, 5)
camo = mix((.33, .35, .24), (.20, .23, .145), step(noise(11, 2.4, 2, 24, (1, 1.8)), .49, .51))
camo = np.where((noise(12, 2.3, 3, 28, (1, 1.8)) > .58)[..., None], (.20, .145, .095), camo)
camo = np.where((noise(13, 2.2, 4, 34, (1, 2)) > .635)[..., None], (.055, .055, .05), camo)
weave = .5 + .25 * np.cos(X * 2 * np.pi * 128) + .25 * np.cos(Y * 2 * np.pi * 128)
save("camo", camo * (.86 + .2 * weave + .1 * (mid - .5))[..., None], weave * .25 + mid * .4, 3)
