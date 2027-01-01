"""A small triangle mesh that can be sliced along any curve while keeping UVs, normals and bone weights."""
import numpy as np


class Surf:
    """v: points, f: triangles, uv: one UV per triangle corner, a: dict of per-point attributes, tag: one label per triangle."""

    def __init__(self, v, f, uv, a=None, tag=None):
        self.v, self.f, self.uv = np.asarray(v, float), np.asarray(f, int), np.asarray(uv, float)
        self.a = a or {}
        self.tag = np.zeros(len(self.f), int) if tag is None else np.asarray(tag)

    def normals(self, weld=True):
        v, f = self.v, self.f
        n = np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]])
        out = np.zeros_like(v)
        for k in range(3):
            np.add.at(out, f[:, k], n)
        if weld:
            _, idx = np.unique(np.round(v, 6), axis=0, return_inverse=True)
            idx = idx.ravel()
            s = np.zeros((idx.max() + 1, 3)); np.add.at(s, idx, out); out = s[idx]
        return out / np.maximum(np.linalg.norm(out, axis=1, keepdims=True), 1e-12)

    def split(self, pick):
        """pick: {(low, high) point pair: fraction from low to high}. Adds points there and re-triangulates."""
        if not pick:
            return
        base, keys = len(self.v), list(pick)
        new = {k: base + i for i, k in enumerate(keys)}
        e = np.array(keys); t = np.array([pick[k] for k in keys])[:, None]
        mix = lambda x: np.concatenate([x, x[e[:, 0]] * (1 - t) + x[e[:, 1]] * t])
        self.v = mix(self.v)
        self.a = {k: mix(x) for k, x in self.a.items()}
        F, U, T = [], [], []
        for f, uv, tag in zip(self.f.tolist(), self.uv, self.tag):
            ring, cut = [], []
            for k in range(3):
                i, j = f[k], f[(k + 1) % 3]
                ring.append((i, uv[k]))
                m = new.get((i, j) if i < j else (j, i))
                if m is not None:
                    s = pick[(i, j) if i < j else (j, i)]
                    s = s if i < j else 1 - s
                    cut.append(len(ring)); ring.append((m, uv[k] * (1 - s) + uv[(k + 1) % 3] * s))
            n = len(ring)
            if n == 3:
                tris = [(0, 1, 2)]
            elif n == 4:
                c = cut[0]; tris = [(c, (c + 1) % 4, (c + 2) % 4), (c, (c + 2) % 4, (c + 3) % 4)]
            elif n == 5:  # the corner between the two cuts comes off, the rest is a quad
                a, b = cut if (cut[1] - cut[0]) == 2 else (cut[1], cut[0])
                q = [b, (b + 1) % 5, (b + 2) % 5, a]
                tris = [(a, (a + 1) % 5, b), (q[0], q[1], q[2]), (q[0], q[2], q[3])]
            else:
                tris = [(1, 2, 3), (3, 4, 5), (5, 0, 1), (1, 3, 5)]
            for tri in tris:
                F.append([ring[x][0] for x in tri]); U.append([ring[x][1] for x in tri]); T.append(tag)
        self.f, self.uv, self.tag = np.array(F), np.array(U), np.array(T)

    def edges(self, mask=None):
        f = self.f if mask is None else self.f[mask]
        e = np.sort(np.concatenate([f[:, [0, 1]], f[:, [1, 2]], f[:, [2, 0]]]), 1)
        return np.unique(e, axis=0)

    def refine(self, field, band, longest, near, rounds=2):
        """Shorten edges near field = 0 so a cut can be ragged."""
        for _ in range(rounds):
            d, m = field(self.v), near(self.v)
            e = self.edges()
            length = np.linalg.norm(self.v[e[:, 0]] - self.v[e[:, 1]], axis=1)
            hit = m[e].any(1) & ((np.abs(d[e]).min(1) < band) | (d[e].prod(1) < 0)) & (length > longest)
            self.split({tuple(x): 0.5 for x in e[hit].tolist()})

    def cut(self, field, near, snap=0.15):
        """Slice along field = 0 where near(points) holds. Returns side (+1, -1, 0 = not near) per triangle."""
        d, m = field(self.v).copy(), near(self.v)
        e = self.edges((m[self.f]).any(1))
        a, b = d[e[:, 0]], d[e[:, 1]]
        cross = (a * b < 0) & m[e].any(1)
        t = a / np.where(a - b == 0, 1, a - b)
        d[e[cross & (t < snap), 0]] = 0
        d[e[cross & (t > 1 - snap), 1]] = 0
        a, b = d[e[:, 0]], d[e[:, 1]]
        cross = (a * b < 0) & m[e].any(1)
        t = a / np.where(a - b == 0, 1, a - b)
        self.a["_d"] = d[:, None]; self.a["_m"] = m.astype(float)[:, None]
        self.split({tuple(x): s for x, s in zip(e[cross].tolist(), t[cross])})
        d, m = self.a.pop("_d")[:, 0], self.a.pop("_m")[:, 0]
        d[len(d) - cross.sum():] = 0
        return np.where((m[self.f] > 0).any(1), np.sign(np.round(d[self.f].sum(1), 12)), 0)

    def sub(self, mask, flip=False):
        f = self.f[mask]
        used, inv = np.unique(f, return_inverse=True)
        f, uv = inv.reshape(f.shape), self.uv[mask]
        if flip:
            f, uv = f[:, ::-1], uv[:, ::-1]
        return Surf(self.v[used], f, uv, {k: x[used] for k, x in self.a.items()}, self.tag[mask])

    def components(self, walls):
        """Label connected triangles; walls is a set of edges that separate."""
        owner = {}
        parent = list(range(len(self.f)))

        def root(i):
            while parent[i] != i:
                parent[i] = parent[parent[i]]; i = parent[i]
            return i
        for i, f in enumerate(self.f.tolist()):
            for k in range(3):
                e = tuple(sorted((f[k], f[(k + 1) % 3])))
                if e in walls:
                    continue
                if e in owner:
                    parent[root(i)] = root(owner[e])
                else:
                    owner[e] = i
        return np.array([root(i) for i in range(len(self.f))])

    def rim(self, mask):
        """Ordered loops of points around the triangles in mask, where they meet triangles outside it."""
        inside, nxt = {}, {}
        for f, m in zip(self.f.tolist(), mask):
            for k in range(3):
                inside[(f[k], f[(k + 1) % 3])] = bool(m)
        for (i, j), m in inside.items():
            if m and inside.get((j, i)) is False:
                nxt.setdefault(i, []).append(j)
        loops = []
        while nxt:
            start = next(iter(nxt)); loop, at = [start], nxt[start].pop()
            if not nxt[start]:
                del nxt[start]
            while at != start and at in nxt:
                loop.append(at); to = nxt[at].pop()
                if not nxt[at]:
                    del nxt[at]
                at = to
            loops.append(loop)
        return loops


def merge(parts):
    keys = set.intersection(*(set(p.a) for p in parts))
    n = np.cumsum([0] + [len(p.v) for p in parts])
    return Surf(np.concatenate([p.v for p in parts]), np.concatenate([p.f + o for p, o in zip(parts, n)]),
                np.concatenate([p.uv for p in parts]), {k: np.concatenate([p.a[k] for p in parts]) for k in keys},
                np.concatenate([p.tag for p in parts]))


class Noise:
    """Smooth repeatable 3D noise, about -1 to 1."""

    def __init__(self, seed=7, size=48):
        self.g = np.random.default_rng(seed).uniform(-1, 1, (size,) * 3).astype(np.float32)

    def __call__(self, p, freq, octaves=1, gain=0.5):
        from scipy.ndimage import map_coordinates
        out, amp, total = 0, 1.0, 0
        p = np.asarray(p, np.float32)
        for o in range(octaves):
            q = p * (freq * 2 ** o) + 17.3 * o + 100
            k = np.floor(q); r = q - k; r = r * r * (3 - 2 * r)
            out = out + amp * map_coordinates(self.g, (k + r).T, order=1, mode="grid-wrap")
            total += amp; amp *= gain
        return out / total * 1.6
