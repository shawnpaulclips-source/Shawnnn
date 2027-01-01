"""Makes the wasteland's tiling textures. Run: python3 make_textures.py"""
import os
import numpy as np
from PIL import Image, ImageFilter

N = 512
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "tex")
rng = np.random.default_rng(7)


def noise(scale, octaves=5, sx=1.0, sy=1.0):
    """Tiling fractal noise in 0..1, shaped in frequency space."""
    fy = np.fft.fftfreq(N)[:, None] * N * sy
    fx = np.fft.fftfreq(N)[None, :] * N * sx
    f = np.hypot(fx, fy)
    amp = np.where(f < 0.5, 0, 1 / (1 + (f / scale) ** (1 + 6 / octaves)))
    n = np.fft.ifft2(np.fft.fft2(rng.standard_normal((N, N))) * amp).real
    lo, hi = np.percentile(n, [1, 99])
    return np.clip((n - lo) / (hi - lo), 0, 1)


def mix(a, b, t):
    t = np.clip(t, 0, 1)[..., None]
    return np.asarray(a, float) * (1 - t) + np.asarray(b, float) * t


SHEET = {}


def save(name, img, gain=1.0):
    SHEET[name] = Image.fromarray(np.clip(img * gain, 0, 255).astype(np.uint8))


def streaks():
    return noise(8, 5, sx=1, sy=14) * noise(3)


def cracks(width=0.012, scale=5):
    a = np.abs(noise(scale, 6) - 0.5)
    return np.clip(1 - a / width, 0, 1) * (noise(3) > 0.55)


Y, X = np.mgrid[0:N, 0:N]
grain = noise(120, 9)[..., None] * 30 - 15

img = mix((128, 122, 112), (92, 86, 78), noise(6)) + grain
img = mix(img, (52, 44, 36), streaks() * 1.3)
save("concrete", mix(img, (30, 26, 22), cracks()))

img = mix((150, 138, 112), (118, 102, 78), noise(5)) + grain * .6
img = mix(img, (74, 50, 28), np.clip(streaks() * 1.8 - .25, 0, 1))
save("plaster", mix(img, (58, 52, 44), cracks(.008)))

stripe = ((X // 32) % 2) * 0.22
flower = np.exp(-(((X % 64) - 32) ** 2 + ((Y % 64) - 32) ** 2) / 90.0) * .55
img = mix((126, 128, 98), (96, 104, 82), stripe * 3) + grain * .5
img = mix(img, (142, 88, 72), flower)
img = mix(img, (62, 48, 30), np.clip(noise(4) * 1.7 - .8, 0, 1))
save("wallpaper", mix(img, (150, 140, 120), (noise(5) > .87) * .8))

plank = Y // 64
shade = rng.uniform(.75, 1.15, 8)[plank][..., None]
fibre = noise(40, 7, sx=.08, sy=1)
img = mix((104, 74, 48), (66, 44, 28), fibre) * shade + grain * .4
gap = (Y % 64 < 3) | ((X + plank * 180) % 512 < 3)
save("floor", mix(mix(img, (20, 14, 10), gap * .9), (48, 42, 36), noise(4) * .5))

shade = rng.uniform(.9, 1.06, 8)[plank][..., None]
img = mix((158, 150, 134), (128, 118, 102), noise(30, 6, sx=.1)) * shade
img = mix(img, (78, 58, 40), np.clip(noise(6) * 2 - 1.15, 0, 1))
img = mix(img, (34, 28, 24), np.clip(1 - (Y % 64) / 7.0, 0, 1) * .8)
save("siding", mix(img, (40, 34, 30), streaks() * .9))

img = mix((58, 56, 55), (40, 39, 40), noise(5)) + grain * 1.3
save("asphalt", mix(mix(img, (104, 98, 90), np.clip(noise(3) * 1.6 - .7, 0, 1)), (16, 15, 15), cracks(.02, 4)))

img = mix((118, 112, 104), (82, 76, 70), noise(4)) + grain * .8
img = mix(img, (52, 46, 42), np.clip(noise(20, 7) * 2 - 1.2, 0, 1))
save("ash", mix(img, (132, 126, 118), noise(9) ** 3))

ridge = np.sin(X / N * 2 * np.pi * 16)
img = mix((98, 104, 102), (70, 74, 74), noise(6)) * (1 + .22 * ridge[..., None])
save("metal", mix(img, (108, 58, 30), np.clip(noise(5) * 1.8 - .8 + streaks() * .6, 0, 1)))

img = mix((112, 62, 34), (62, 36, 24), noise(8)) + grain
save("rust", mix(img, (142, 88, 48), np.clip(noise(20) * 1.8 - 1, 0, 1)))

img = mix((90, 96, 74), (70, 76, 58), noise(5)) + grain * .4
img = mix(img, (104, 62, 34), np.clip(noise(9, 6) * 2.4 - 1.65, 0, 1))
save("paint", mix(img, (40, 38, 32), streaks() * .8))

tile = (X % 64 < 3) | (Y % 64 < 3)
shade = rng.uniform(.88, 1.05, (8, 8))[Y // 64, X // 64][..., None]
img = mix((164, 168, 158), (134, 138, 124), noise(5)) * shade
img = mix(img, (60, 54, 44), tile * .85)
save("tile", mix(img, (86, 62, 36), np.clip(noise(4) * 1.8 - .95, 0, 1)))

row = Y // 32
bx = X + (row % 2) * 32
mortar = (bx % 64 < 4) | (Y % 32 < 4)
shade = rng.uniform(.72, 1.12, (16, 9))[row, (bx // 64) % 8][..., None]
img = mix((116, 62, 48), (88, 46, 38), noise(12)) * shade + grain
save("brick", mix(mix(img, (104, 98, 90), mortar * .9), (30, 26, 24), noise(4) * .6))

weave = (np.sin(X * np.pi / 2) * np.sin(Y * np.pi / 2))[..., None] * 8
img = mix((112, 104, 90), (84, 76, 66), noise(5)) + weave + grain * .5
save("cloth", mix(img, (66, 34, 24), np.clip(noise(4) * 1.8 - 1.05, 0, 1)))

img = mix((26, 23, 22), (46, 40, 37), noise(16, 7)) + grain * .5
ember = np.abs(noise(9, 6) - .5) < .012
save("char", mix(img, (104, 32, 12), ember * .8))

img = mix((92, 26, 20), (58, 12, 10), noise(10)) + grain
save("gore", mix(img, (126, 62, 46), np.clip(noise(18) * 2 - 1.3, 0, 1)))

# One sheet, cut into a texture array by Godot, so a whole house is one draw call.
# The order here is the order of WLBuild.LAYERS.
ORDER = ["ash", "asphalt", "brick", "char", "cloth", "concrete", "floor", "gore",
         "metal", "paint", "plaster", "rust", "siding", "tile", "wallpaper", "plain"]
SHEET["plain"] = Image.new("RGB", (N, N), (200, 200, 200))
sheet = Image.new("RGB", (N * 4, N * 4))
for i, name in enumerate(ORDER):
    sheet.paste(SHEET[name], (i % 4 * N, i // 4 * N))
sheet.save(os.path.join(OUT, "surfaces.png"))
