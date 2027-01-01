"""Paint the zombie's textures from 3D noise, so there are no seams and every sore has matching bumps and shine."""
import numpy as np
from PIL import Image
from scipy.ndimage import distance_transform_edt, gaussian_filter
from scipy.spatial import cKDTree

from surf import Noise

# Areas of the inside texture, as u0, v0, u1, v1 with v pointing up.
TILES = {"flesh": (0, .5, .5, 1), "stump": (.5, .75, .75, 1), "bone": (.75, .875, .875, 1), "artery": (.875, .875, 1, 1),
         "teeth": (.75, .75, .875, .875), "eye": (.875, .75, 1, .875), "tongue": (.5, .625, .625, .75), "wound": (.625, .5, .75, .625), "free": (0, 0, 1, .5)}
n1, n2, n3 = Noise(11), Noise(23), Noise(37)
rgb = lambda *c: np.array(c, np.float32)
step = lambda a, b, x: (lambda t: t * t * (3 - 2 * t))(np.clip((x - a) / (b - a), 0, 1))
mix = lambda a, b, t: a + (b - a) * (t[:, None] if np.ndim(t) else t)


def tile_uv(name, uv):
    u0, v0, u1, v1 = TILES[name]
    uv = np.clip(np.asarray(uv, float), 0.008, 0.992) if name != "flesh" else np.asarray(uv, float)
    return uv * [u1 - u0, v1 - v0] + [u0, v0]


class Canvas:
    """Colour, height (metres), roughness and glow images, filled through a map of which 3D point each pixel shows."""

    def __init__(self, size):
        self.size = size
        self.pos = np.zeros((size, size, 3), np.float32)
        self.tri = np.full((size, size), -1, np.int32)
        self.bary = np.zeros((size, size, 3), np.float32)
        self.color = np.full((size, size, 3), 0.1, np.float32)
        self.height = np.zeros((size, size), np.float32)
        self.rough = np.full((size, size), 0.7, np.float32)
        self.glow = np.zeros((size, size, 3), np.float32)
        self.count = 0

    def stamp(self, v, f, uv):
        """Register triangles. Returns the pixels (rows, cols, triangle, barycentric) they cover."""
        S, hits = self.size, []
        q = np.stack([uv[..., 0] * S - 0.5, (1 - uv[..., 1]) * S - 0.5], -1)
        for i, t in enumerate(q):
            x0, y0 = np.maximum(np.floor(t.min(0)).astype(int), 0); x1, y1 = np.minimum(np.ceil(t.max(0)).astype(int), S - 1)
            if x1 < x0 or y1 < y0:
                continue
            (ax, ay), (bx, by), (cx, cy) = t
            den = (by - cy) * (ax - cx) + (cx - bx) * (ay - cy)
            if abs(den) < 1e-9:
                continue
            X, Y = np.meshgrid(np.arange(x0, x1 + 1), np.arange(y0, y1 + 1))
            a = ((by - cy) * (X - cx) + (cx - bx) * (Y - cy)) / den; b = ((cy - ay) * (X - cx) + (ax - cx) * (Y - cy)) / den
            m = (a >= -1e-4) & (b >= -1e-4) & (a + b <= 1.0001)
            if m.any():
                hits.append((Y[m], X[m], np.full(m.sum(), i), a[m], b[m]))
        r, c, k, a, b = (np.concatenate(x) for x in zip(*hits))
        w = np.stack([a, b, 1 - a - b], 1)
        self.tri[r, c] = k + self.count; self.count += len(f)
        self.pos[r, c] = (v[f[k]] * w[..., None]).sum(1)
        return r, c, k, w

    def put(self, rc, color, height, rough, glow=None):
        r, c = rc
        self.color[r, c] = np.clip(color, 0, 1); self.height[r, c] = height; self.rough[r, c] = np.clip(rough, 0.05, 1)
        if glow is not None:
            self.glow[r, c] = glow

    def finish(self, strength=1.0):
        """Bleed edges outward and turn height into a normal map."""
        empty = self.tri < 0
        idx = distance_transform_edt(empty, return_distances=False, return_indices=True)
        for a in ("color", "height", "rough", "glow", "pos"):
            setattr(self, a, getattr(self, a)[tuple(idx)])
        diff = lambda img, ax: (np.roll(img, -1, ax) - np.roll(img, 1, ax)) / 2
        pu, pv = np.linalg.norm(diff(self.pos, 1), axis=-1), np.linalg.norm(diff(self.pos, 0), axis=-1)
        cap = lambda s: np.clip(s, np.percentile(s[~empty], 5), np.percentile(s[~empty], 80))  # ignore jumps across seams
        hu, hv = diff(self.height, 1) / cap(pu), diff(self.height, 0) / cap(pv)
        lim = 1.6
        hu, hv = np.clip(hu * strength, -lim, lim), np.clip(hv * strength, -lim, lim)
        edge = distance_transform_edt(~empty) < 2
        hu[edge] = hv[edge] = 0
        n = np.stack([-hu, hv, np.ones_like(hu)], -1)
        n /= np.linalg.norm(n, axis=-1, keepdims=True)
        as8 = lambda a: Image.fromarray((np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8))
        orm = np.stack([np.ones_like(self.rough), self.rough, np.zeros_like(self.rough)], -1)
        return {"color": as8(self.color), "normal": as8(n * 0.5 + 0.5), "orm": as8(orm), "glow": as8(self.glow)}


def cells(p, size, seed=1):
    """Distance to the nearest crack in a dried-mud pattern, 0 on the crack."""
    lo = p.min(0) - size * 2
    q = (p - lo) / size
    near = np.unique(np.floor(q).astype(np.int32), axis=0)
    around = np.stack(np.meshgrid(*[[-1, 0, 1]] * 3, indexing="ij"), -1).reshape(-1, 3)
    grid = np.unique((near[:, None] + around).reshape(-1, 3), axis=0)
    jit = np.random.default_rng(seed).random((4096, 3))
    pts = grid + jit[(grid @ [73, 179, 283]) % 4096]
    d, _ = cKDTree(pts).query(q, k=2, workers=-1)
    return (d[:, 1] - d[:, 0]) * size


def blood(p, amount, seed=0.0):
    """Runs of old and fresh blood. amount is 0 to 1 per point."""
    drip = n2(p * [1, 0.16, 1] + seed, 75, 3) * 0.5 + 0.5
    spat = n1(p + seed, 60, 4) * 0.5 + 0.5
    return step(0.42, 0.60, amount * 1.15 + (drip * 0.6 + spat * 0.4 - 0.5) * 0.9)


def meat(p, axis=None):
    """Raw muscle: wet, stringy, streaked with fat."""
    big = n1(p, 28, 3)
    if axis is None:
        fib = n2(p * [1, 0.14, 1], 420, 2)
    else:
        along = (p * axis).sum(1, keepdims=True) * axis
        fib = n2(p - along * 0.9, 420, 2)
    c = mix(rgb(.27, .035, .032), rgb(.13, .014, .018), step(-.4, .6, big))
    c = mix(c, rgb(.43, .12, .09), step(.1, .9, fib) * 0.5)
    fat = step(.48, .72, n3(p, 70, 3))
    c = mix(c, rgb(.62, .47, .26), fat * 0.55)
    return c, fib * 0.00028 + big * 0.0005 + fat * 0.0002, 0.30 + 0.16 * step(-.5, .5, big)


def skin(cv, g, hem, waist, legs):
    """The outside of the body, and the torn uniform trousers."""
    B, raw = g["B"], g["raw"]
    cav = concavity(raw)
    r, c, k, w = cv.stamp(raw.v, raw.f, raw.uv)
    p = cv.pos[r, c].astype(np.float32)
    dark = (cav[raw.f[k]] * w).sum(1)
    u, v = np.clip(c * 1024 // cv.size, 0, 1023), np.clip(r * 1024 // cv.size, 0, 1023)
    mask = {m: B[f"mask_{m}"][v, u] / 255.0 for m in ("lips", "fingernails", "toenails", "eyelids")}
    head = step(1.50, 1.53, p[:, 1])

    a, b, d = n1(p, 5, 4), n2(p, 13, 4), n3(p, 45, 4)
    base = mix(rgb(.40, .40, .30), rgb(.47, .39, .33), step(-.4, .5, a))
    base = mix(base, rgb(.25, .30, .20), step(.05, .65, b) * 0.75)            # rot
    base = mix(base, rgb(.27, .15, .20), step(.15, .6, n3(p + 3, 9, 4)) * 0.75)  # bruising
    base = base * (0.84 + 0.30 * step(-.7, .7, d))[:, None]
    fine = n1(p, 420, 2); pore = n2(p, 900, 1)
    h = fine * 0.00016 + pore * 0.00007 + d * 0.0007
    rough = 0.60 + 0.12 * d

    vein = np.abs(n2(p + 9, 17, 3)); where = step(-.1, .5, n1(p + 5, 6, 2))
    vline = (1 - step(0.0, 0.045, vein)) * where
    base = mix(base, rgb(.13, .09, .15), vline * 0.8); h = h + vline * 0.0006

    crack = cells(p + 0.006 * np.stack([n1(p, 60), n2(p, 60), n3(p, 60)], 1), 0.021)
    dry = step(-.05, .45, n3(p + 11, 7, 3))
    line = (1 - step(0.0002, 0.0017 + 0.0012 * (d + .3), crack)) * dry * (1 - .55 * head) * step(-.5, .1, n2(p + 40, 22, 2))
    base = mix(base, rgb(.17, .035, .03), line * 0.9); h = h - line * 0.0011

    # Burnt to a crisp on one side, still hot in the deepest cracks.
    side = -p[:, 0] * 1.5 + (p[:, 1] - 1.15) * 0.45
    burn = step(.10, .32, n1(p + 21, 5.5, 4) * 0.62 + side * 0.85)
    ash = mix(rgb(.030, .026, .024), rgb(.17, .155, .145), step(.15, .75, n2(p, 60, 4)) * 0.65)
    split = cells(p + 0.004 * np.stack([n2(p, 80), n3(p, 80), n1(p, 80)], 1), 0.014, 5)
    hot = (1 - step(0.0002, 0.0020, split)) * burn
    base = mix(base, ash, burn * 0.93); base = mix(base, rgb(.34, .05, .02), hot * 0.85)
    h = h * (1 - burn * .4) + burn * (step(0, .004, split) * 0.0013 - 0.0006); rough = rough + burn * 0.22
    ember = hot * step(.1, .6, n3(p, 14, 2))

    # Places where the skin has sloughed off.
    cheek = np.exp(-((p - [-0.047, 1.612, 0.075]) ** 2 / np.array([.022, .024, .05]) ** 2).sum(1)) * 1.15
    brow = np.exp(-((p - [0.045, 1.70, 0.08]) ** 2 / .026 ** 2).sum(1)) * 0.85
    shin = np.exp(-((p - [0.17, 0.36, 0.06]) ** 2 / np.array([.05, .08, .06]) ** 2).sum(1)) * 0.9
    arm = np.exp(-((p - [0.40, 1.16, 0.1]) ** 2 / np.array([.05, .05, .07]) ** 2).sum(1)) * 0.95
    sl = n2(p + 31, 10, 4) * 0.8 + n3(p, 70, 2) * 0.10 + cheek + brow + shin + arm - head * 0.10
    raw_ = step(.58, .62, sl); lip = step(.50, .58, sl) * (1 - raw_)
    mc, mh, mr = meat(p)
    base = mix(base, rgb(.22, .05, .04), lip * 0.85); h = h + lip * 0.0009
    base = mix(base, mc, raw_); h = np.where(raw_ > 0.5, mh - 0.0013, h); rough = rough * (1 - raw_) + mr * raw_
    glow = (rgb(1, .28, .04) * (ember * (1 - raw_) * 0.55)[:, None]) + rgb(.25, .9, .12) * (line * step(.35, .8, n1(p + 2, 8, 2)) * (1 - raw_) * 0.22)[:, None]

    eye = np.minimum(*(np.linalg.norm((p - g["eyes"][s][0]) * [0.85, 1, .6], axis=1) for s in ("Left", "Right")))
    pit = np.exp(-(eye / 0.021) ** 2) * head
    base = mix(base, rgb(.075, .028, .04), pit * 0.88)
    base = mix(base, rgb(.22, .05, .05), step(.3, .8, mask["lips"]) * .8)
    nail = np.maximum(mask["fingernails"], mask["toenails"])
    base = mix(base, rgb(.16, .13, .07), step(.3, .7, nail) * 0.9); rough = np.where(nail > .5, .4, rough)
    lid = step(.3, .8, mask["eyelids"]); base = mix(base, rgb(.20, .04, .05), lid * .5)

    teeth = B["tail"]["Jaw"]
    mouth = np.exp(-(np.linalg.norm((p - [0, teeth[1] + 0.035, teeth[2]]) * [1, .8, .7], axis=1) / .036) ** 2) * 1.05 * (1 - .75 * step(teeth[1] + .052, teeth[1] + .068, p[:, 1]))
    chest = np.exp(-(np.abs(p[:, 0] - .01) / .07) ** 2) * step(.0, .05, p[:, 2]) * step(1.02, 1.5, p[:, 1]) * (1 - step(1.53, 1.56, p[:, 1])) * .50
    hands = step(.40, .50, np.abs(p[:, 0])) * .58
    bl = blood(p, np.maximum.reduce([mouth, chest, hands]))
    bc = mix(rgb(.12, .010, .010), rgb(.25, .014, .014), step(-.3, .5, n1(p, 30, 2)))
    base = mix(base, bc, bl * 0.88); rough = rough * (1 - bl) + (.50 + .12 * fine) * bl; h = h + bl * 0.00025; glow = glow * (1 - bl * .8)[:, None]
    shade = 1 - np.clip(dark, -.25, 1) * 0.42
    base = base * np.clip(shade, .4, 1.1)[:, None]

    wear = (hem(p) > -0.004) & (waist(p) > -0.004) & legs(p)
    if wear.any():
        q = p[wear]
        pick = lambda f, s, t: (n1(q * [1, 1.5, 1] + s, f, 2) > t)[:, None]
        cl = np.where(pick(15, 1, .12), rgb(.33, .30, .19), rgb(.21, .225, .13)); cl = np.where(pick(19, 7, .28), rgb(.15, .11, .07), cl)
        cl = np.where(pick(23, 13, .42), rgb(.035, .035, .03), cl)
        weave = np.sin(q[:, 1] * 3300) * 0.5 + np.sin((q[:, 0] + q[:, 2]) * 3300) * 0.5
        dirt = step(-.1, .7, n3(q, 9, 4)); cl = mix(cl, rgb(.13, .10, .07), dirt * .45)
        scorch = step(.15, .5, n2(q + 4, 6, 4)); cl = mix(cl, rgb(.03, .027, .025), scorch * .65)
        tear = 1 - step(.0, .025, hem(q)); cl = mix(cl, rgb(.05, .03, .025), tear * .7)
        bs = blood(q, .36 + .25 * step(.8, 1.0, q[:, 1]), 3.0); cl = mix(cl, rgb(.14, .012, .012), bs * .85)
        wrinkle = 1 - np.abs(n2(q * [1, 2.2, 1], 26, 2)) * 2
        seam = np.exp(-((q[:, 2] - .012 + .1 * (q[:, 1] - .9)) / .0016) ** 2) * (np.abs(q[:, 0]) > .17)
        base[wear] = cl * (0.86 + 0.14 * weave)[:, None] * (1 - .5 * seam)[:, None]
        h[wear] = weave * 0.00010 + wrinkle * 0.0016 + n1(q, 90, 2) * .0004 - seam * .0008
        rough[wear] = .93 - bs * .35; glow[wear] = 0
    cv.put((r, c), base, h, rough, glow)
    # Simple eyes and teeth for the far-away versions, which use one material.
    for g_, col in ((1, rgb(.62, .60, .42)), (2, rgb(.62, .60, .42)), (3, rgb(.45, .36, .2)), (4, rgb(.45, .36, .2))):
        q = B["faces"][B["group"] == g_]; fu = B["uvs"][B["face_uvs"][B["group"] == g_]]
        f = np.concatenate([q[:, [0, 1, 2]], q[:, [0, 2, 3]]]); uv = np.concatenate([fu[:, [0, 1, 2]], fu[:, [0, 2, 3]]])
        r, c, k, w = cv.stamp(B["verts"], f, uv)
        p = cv.pos[r, c]
        shade = np.ones(len(p))
        if g_ < 3:
            e = g["eyes"]["Left" if g_ == 1 else "Right"][0]
            shade = step(.0025, .0045, np.linalg.norm((p - e)[:, :2], axis=1)) * .85 + .15
        cv.put((r, c), col * shade[:, None], np.zeros(len(p)), np.full(len(p), .3))


def concavity(s):
    """Positive in creases and hollows, for dirt and shadow."""
    e, n = s.edges(), s.normals(weld=False)
    deg = np.maximum(np.bincount(e.ravel(), minlength=len(s.v)), 1)

    def avg(x):
        o = np.zeros_like(x); np.add.at(o, e[:, 0], x[e[:, 1]]); np.add.at(o, e[:, 1], x[e[:, 0]])
        return o / deg.reshape(-1, *[1] * (x.ndim - 1))
    v, out = s.v.copy(), 0
    for i in range(24):
        v = avg(v)
        if i in (2, 8, 23):
            out = out + ((v - s.v) * n).sum(1) / {2: .0016, 8: .004, 23: .010}[i]
    return np.clip(avg(avg(out / 2)), -1, 1)


def flesh(cv, g):
    """Muscle under the skin, with each real muscle's border and grain."""
    raw, (pts, ids) = g["raw"], g["muscles"]
    r, c, k, w = cv.stamp(raw.v, raw.f, tile_uv("flesh", raw.uv))
    p = cv.pos[r, c].astype(np.float32)
    d, i = cKDTree(pts).query(p, k=10, workers=-1)
    own = ids[i[:, 0]]
    other = np.where(ids[i] != own[:, None], d, np.inf).min(1)
    gap = np.where(np.isfinite(other), other - d[:, 0], .02)
    axis = np.zeros((ids.max() + 1, 3), np.float32)
    for m in range(len(axis)):
        q = pts[ids == m]
        axis[m] = np.linalg.svd(q - q.mean(0), full_matrices=False)[2][0]
    col, h, rough = meat(p, axis[own])
    tone = (np.sin(own * 12.9898) * 43758.5453) % 1
    col = col * (0.75 + 0.5 * tone)[:, None]
    groove = 1 - step(.0005, .005, gap)
    col = mix(col, rgb(.55, .42, .30), groove * .38); col = mix(col, rgb(.09, .008, .012), (1 - step(0, .0018, gap)) * .8)
    h = h - groove * .0016
    rot = step(.15, .6, n3(p + 8, 11, 4)); col = mix(col, rgb(.13, .11, .05), rot * .55)
    cv.put((r, c), col, h, rough)


def flat(cv, name):
    """Pixels of a shared tile, with its own made-up 3D positions (1 tile = 12 cm)."""
    u0, v0, u1, v1 = (np.array(TILES[name]) * cv.size).astype(int)
    r, c = (x.ravel() for x in np.mgrid[cv.size - v1:cv.size - v0, u0:u1])
    s, t = (c - u0 + .5) / (u1 - u0), 1 - (r - (cv.size - v1) + .5) / (v1 - v0)
    p = np.stack([s * .12, t * .12, np.full(len(s), {"stump": 3., "bone": 4., "artery": 5., "teeth": 6., "eye": 7., "tongue": 8., "wound": 9.}[name])], 1).astype(np.float32)
    cv.pos[r, c] = p; cv.tri[r, c] = cv.count; cv.count += 1
    return (r, c), s, t, p


def bone_look(p, gore):
    c = mix(rgb(.60, .51, .34), rgb(.40, .31, .18), step(-.4, .6, n1(p, 22, 4)))
    c = mix(c, rgb(.20, .14, .08), (1 - step(0, .05, np.abs(n2(p, 48, 3)))) * .6)
    b = step(.30, .62, n3(p, 26, 4) + gore)
    c = mix(c, rgb(.25, .02, .018), b * .85)
    return c, n1(p, 300, 2) * .0002 - b * .0001, .55 - b * .2


def inside(cv, g):
    flesh(cv, g)
    at, s, t, p = flat(cv, "stump")
    rad = np.hypot(s - .5, t - .5) * 2
    c, h, ro = meat(p * [1, 1, 1], None)
    c = mix(c, rgb(.13, .01, .012), step(.2, .8, n2(p, 90, 3)) * .6)
    fat = np.exp(-((rad - .87 + .05 * n1(p, 60)) / .045) ** 2); c = mix(c, rgb(.66, .50, .25), fat * .7)
    c = mix(c, rgb(.07, .03, .03), step(.93, .99, rad) * .9)
    cv.put(at, c, h * 2, ro * .8)
    at, s, t, p = flat(cv, "bone"); c, h, ro = bone_look(p, .15 + .5 * (1 - t)); c = mix(c, rgb(.33, .03, .03), step(.86, .93, t)); cv.put(at, c, h, ro)
    at, s, t, p = flat(cv, "artery")
    c = mix(rgb(.42, .03, .03), rgb(.20, .01, .02), step(-.5, .5, n1(p, 60, 3))); cv.put(at, c, n1(p, 200, 2) * .0002, np.full(len(s), .28))
    at, s, t, p = flat(cv, "teeth")
    c = mix(rgb(.58, .46, .24), rgb(.26, .15, .07), step(-.2, .6, n1(p, 70, 4))); c = mix(c, rgb(.22, .02, .02), step(.35, .05, t) * .8)
    cv.put(at, c, n1(p, 200, 2) * .0002, np.full(len(s), .3))
    at, s, t, p = flat(cv, "wound")  # across: along the cut, up: from the bottom of the cut to its lip
    c, h, ro = meat(p * [.5, 1, 1]); c = mix(rgb(.16, .012, .014), c * 1.9, step(.05, .5, t))
    c = mix(c, rgb(.66, .47, .24), step(.74, .80, t + .06 * n1(p, 90, 2)) * .85); cv.put(at, c, h * 2, np.full(len(s), .28))
    at, s, t, p = flat(cv, "tongue"); c, h, ro = meat(p); cv.put(at, mix(c, rgb(.16, .05, .07), .6), h * 2, ro)
    at, s, t, p = flat(cv, "eye")
    rad = np.hypot(s - .5, t - .5) * 2; ang = np.arctan2(t - .5, s - .5)
    c = mix(rgb(.66, .63, .46), rgb(.55, .30, .20), step(.35, .9, rad))
    ray = np.stack([np.cos(ang) * 2, np.sin(ang) * 2, rad * .6], 1)
    vein = (1 - step(0, .10, np.abs(n2(ray, 3.2, 3)))) * step(.22, .40, rad); c = mix(c, rgb(.48, .03, .03), vein * .9)
    iris = 1 - step(.185, .205, rad); ic = mix(rgb(.62, .66, .50), rgb(.36, .42, .28), step(-.3, .5, n1(ray, 9, 2))); c = mix(c, ic, iris)
    c = mix(c, rgb(.10, .11, .07), np.exp(-((rad - .195) / .014) ** 2) * .85); c = mix(c, rgb(.07, .07, .055), 1 - step(.055, .085, rad))
    cv.put(at, c, np.zeros(len(s)), np.full(len(s), .12), rgb(.30, .55, .10) * (iris * step(.07, .10, rad) * .16)[:, None])

    for name, (v, f, uv) in g["unwrapped_uv"].items():
        r, cc, k, w = cv.stamp(v, f, uv)
        p = cv.pos[r, cc].astype(np.float32)
        kind = name.split("_")[1]
        if name.startswith(("Bone", "Rib")):
            c, h, ro = bone_look(p, -.12 if "Skull" in name else .02)
        elif name.startswith("Artery") or kind == "Heart":
            c = mix(rgb(.44, .035, .035), rgb(.19, .012, .02), step(-.5, .5, n1(p, 40, 4)))
            h = n2(p, 120, 3) * .0004; ro = np.full(len(p), .26)
            if kind == "Heart":
                fat = step(.28, .5, n3(p, 45, 3)); c = mix(c, rgb(.62, .44, .20), fat * .7)
                v_ = (1 - step(0, .05, np.abs(n1(p + 2, 38, 2)))); c = mix(c, rgb(.14, .02, .09), v_ * .7); h = h + v_ * .0007 + fat * .0004
        elif kind == "Brain":
            fold = np.abs(n1(p, 75, 2)); groove = 1 - step(0, .16, fold)
            c = mix(rgb(.60, .38, .34), rgb(.24, .04, .05), groove * .9); c = mix(c, rgb(.36, .38, .20), step(.2, .6, n2(p, 16, 3)) * .5)
            h = -groove * .0022; ro = .30 + .1 * groove
        elif kind in ("LungL", "LungR"):
            net = 1 - step(0, .0016, cells(p, .011, 9))
            c = mix(rgb(.44, .17, .17), rgb(.16, .07, .08), step(-.3, .5, n1(p, 18, 4))); c = mix(c, rgb(.05, .03, .035), net * .8)
            h = -net * .0007 + n2(p, 60, 2) * .0006; ro = np.full(len(p), .36)
        elif kind == "Liver":
            c = mix(rgb(.24, .05, .03), rgb(.11, .025, .03), step(-.4, .5, n1(p, 20, 4))); h = n2(p, 50, 3) * .0006; ro = np.full(len(p), .25)
        else:
            c = mix(rgb(.56, .28, .22), rgb(.30, .22, .11), step(-.2, .6, n1(p, 16, 4)))
            v_ = (1 - step(0, .05, np.abs(n2(p, 45, 3)))); c = mix(c, rgb(.38, .03, .05), v_ * .75)
            h = n3(p, 130, 2) * .0005 + v_ * .0003; ro = np.full(len(p), .27)
            c = mix(c, rgb(.24, .015, .015), step(.1, .6, n3(p + 1, 24, 3)) * .6)
        cv.put((r, cc), c, h, ro)
