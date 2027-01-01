"""The zombie's moves. Each clip is a few body targets over time; feet and hands are placed first and the joints solved to reach them."""
import math

import bpy
import numpy as np
from mathutils import Matrix

FPS = 30
SIDE = {"Left": 1, "Right": -1}
C = np.array([[1, 0, 0], [0, 0, -1], [0, 1, 0]], float)  # Y up to Blender
unit = lambda v: np.asarray(v, float) / max(np.linalg.norm(v), 1e-9)
sin = lambda t: math.sin(2 * math.pi * t)
ease = lambda x: (lambda c: c * c * (3 - 2 * c))(min(max(x, 0), 1))


def rot(pitch=0, yaw=0, roll=0):
    """Degrees. +pitch leans forward, +yaw turns to the body's left, +roll tips to the body's right."""
    a, b, c = np.radians([pitch, yaw, -roll])
    X = np.array([[1, 0, 0], [0, math.cos(a), -math.sin(a)], [0, math.sin(a), math.cos(a)]])
    Y = np.array([[math.cos(b), 0, math.sin(b)], [0, 1, 0], [-math.sin(b), 0, math.cos(b)]])
    Z = np.array([[math.cos(c), -math.sin(c), 0], [math.sin(c), math.cos(c), 0], [0, 0, 1]])
    return Y @ X @ Z


def axis_angle(a, t):
    a = unit(a); K = np.array([[0, -a[2], a[1]], [a[2], 0, -a[0]], [-a[1], a[0], 0]])
    return np.eye(3) + math.sin(t) * K + (1 - math.cos(t)) * K @ K


def arc(a, b):
    """Shortest turn taking direction a to direction b."""
    a, b = unit(a), unit(b); v = np.cross(a, b); s = np.linalg.norm(v)
    if s < 1e-7:
        return np.eye(3) if a @ b > 0 else axis_angle(np.cross(a, [0.3, 0.9, 0.1]), math.pi)
    return axis_angle(v, math.atan2(s, a @ b))


# Resting targets, in metres and degrees. Hands are measured from the shoulder in the chest's own frame, feet from the floor.
BASE = dict(hips=(0, -0.045, 0), turn=(4, 0, 0), spine=(7, 0, 0), chest=(9, 0, 0), neck=(6, 0, 0), head=(-8, 0, 0), jaw=8,
            lhand=(0.06, -0.42, 0.10), rhand=(0.06, -0.42, 0.10), lelbow=(0.5, -0.2, -1), relbow=(0.5, -0.2, -1), lcurl=28, rcurl=28, lwrist=10, rwrist=10,
            lfoot=(0, 0, 0), rfoot=(0, 0, 0), lpitch=0, rpitch=0, lknee=(0.12, 0, 1), rknee=(0.12, 0, 1), lshrug=0, rshrug=0, ltoe=0, rtoe=0, lflat=0, rflat=0)


class Body:
    def __init__(self, rig):
        self.rig, self.rest, self.pos, self.tip, self.parent = rig, {}, {}, {}, {}
        self.order = []
        for b in rig.data.bones:  # parents come first
            self.order.append(b.name)
            self.rest[b.name] = C.T @ np.array(b.matrix_local.to_3x3())
            self.pos[b.name] = C.T @ np.array(b.head_local); self.tip[b.name] = C.T @ np.array(b.tail_local)
            self.parent[b.name] = b.parent.name if b.parent else None
        self.palm, self.hand_frame = {}, {}
        for s, x in SIDE.items():
            across = self.pos[s + "LittleProximal"] - self.pos[s + "IndexProximal"]
            along = self.pos[s + "MiddleIntermediate"] - self.pos[s + "MiddleProximal"]
            normal = unit(np.cross(across, along)); normal = normal if normal @ [-x, -0.6, 0] > 0 else -normal
            self.palm[s] = unit(np.cross(along, normal))
            self.hand_frame[s] = self.frame(along, normal)

    @staticmethod
    def frame(along, normal):
        a = unit(along); n = unit(normal - a * (a @ normal))
        return np.stack([a, n, np.cross(a, n)], 1)

    def solve(self, p):
        """Target dict -> (model-space turn per bone, hips shift, worst unreachable distance)."""
        p = {**BASE, **p}
        G, P = {}, {}
        miss = 0.0

        def place(b, turn):
            par = self.parent[b]
            P[b] = P[par] + G[par] @ (self.pos[b] - self.pos[par]) if par else self.pos[b].copy()
            G[b] = turn
        local = lambda b, r: place(b, G[self.parent[b]] @ r)
        place("Root", np.eye(3))
        place("Hips", rot(*p["turn"])); P["Hips"] = self.pos["Hips"] + np.array(p["hips"], float)
        local("Spine", rot(*p["spine"])); half = [x / 2 for x in p["chest"]]
        local("Chest", rot(*half)); local("UpperChest", rot(*half)); local("Neck", rot(*p["neck"])); local("Head", rot(*p["head"]))
        local("Jaw", rot(p["jaw"])); look = p.get("eyes", (0, 0)); local("LeftEye", rot(*look)); local("RightEye", rot(*look))

        def limb(a, b, e, target, pole, floor):
            nonlocal miss
            l1, l2 = np.linalg.norm(self.pos[b] - self.pos[a]), np.linalg.norm(self.pos[e] - self.pos[b])
            d = target - P[a]; far = np.linalg.norm(d); reach = min(max(far, abs(l1 - l2) + 0.02), (l1 + l2) * 0.998)
            miss = max(miss, far - reach); d = unit(d)
            k = (l1 * l1 - l2 * l2 + reach * reach) / (2 * reach); h = math.sqrt(max(l1 * l1 - k * k, 0))
            side = unit(np.asarray(pole, float) - d * (d @ np.asarray(pole, float)))
            for deg in (0, 15, -15, 30, -30, 45, -45, 60, -60, 75, -75, 90, -90, 120, -120, 150, -150, 180):  # never push a knee or elbow through the floor
                turned = axis_angle(d, math.radians(deg)) @ side
                if (P[a] + d * k + turned * h)[1] >= floor:
                    break
            if deg:  # settle exactly at the floor instead of jumping between steps
                lo, hi = 0.0, float(deg)
                for _ in range(12):
                    m_ = (lo + hi) / 2; ok = (P[a] + d * k + axis_angle(d, math.radians(m_)) @ side * h)[1] >= floor
                    lo, hi = (lo, m_) if ok else (m_, hi)
                turned = axis_angle(d, math.radians(hi)) @ side
            side = turned
            mid = P[a] + d * k + side * h; end = P[a] + d * reach
            G[a] = arc(G[a] @ (self.pos[b] - self.pos[a]), mid - P[a]) @ G[a]
            place(b, G[a]); G[b] = arc(G[b] @ (self.pos[e] - self.pos[b]), end - P[b]) @ G[b]
            return end
        for s, x in SIDE.items():
            k = s[0].lower(); m = np.array([x, 1, 1])
            local(s + "Shoulder", rot(0, 0, -x * p[k + "shrug"])); local(s + "UpperArm", np.eye(3))
            chest = G["UpperChest"]
            aim = p.get(k + "at")  # a fixed spot in the world instead of a chest-relative one
            target = np.array(aim, float) if aim is not None else P[s + "UpperArm"] + chest @ (np.array(p[k + "hand"], float) * m)
            pole = np.array(p[k + "elbow"], float) * m
            fingers = [s + f + j for f in ("Index", "Middle", "Ring", "Little", "Thumb") for j in ("Proximal", "Distal")]
            for again in range(5):  # lift the wrist until every finger clears the floor
                before = miss; local(s + "UpperArm", np.eye(3))
                limb(s + "UpperArm", s + "LowerArm", s + "Hand", target, pole if aim is not None else chest @ pole, 0.035)
                bend = lambda deg: axis_angle(self.palm[s], math.radians(deg))
                local(s + "Hand", bend(p[k + "wrist"]))
                if p[k + "flat"] > 0:  # palm down on the floor
                    want = self.frame(np.array([x * 0.25, -0.05, 1]), np.array([0, -1, 0])) @ self.hand_frame[s].T
                    d = want @ G[s + "Hand"].T; ang = math.acos(min(max((np.trace(d) - 1) / 2, -1), 1))
                    if ang > 1e-4:
                        ax = np.array([d[2, 1] - d[1, 2], d[0, 2] - d[2, 0], d[1, 0] - d[0, 1]])
                        G[s + "Hand"] = axis_angle(ax, ang * p[k + "flat"]) @ G[s + "Hand"]
                for f, scale in (("Index", .85), ("Middle", 1), ("Ring", 1.08), ("Little", 1.15)):
                    for j, q in (("Proximal", .8), ("Intermediate", 1.1), ("Distal", .7)):
                        local(s + f + j, bend(p[k + "curl"] * scale * q))
                for j, q in (("Metacarpal", .15), ("Proximal", .35), ("Distal", .5)):
                    local(s + "Thumb" + j, bend(p[k + "curl"] * q))
                low = min((P[f] + G[f] @ (self.tip[f] - self.pos[f]))[1] for f in fingers)
                if low > 0.002 or again == 4:
                    break
                target = target + np.array([0, 0.006 - low, 0]); miss = before
            local(s + "UpperLeg", np.eye(3))
            foot = self.pos[s + "Foot"] + np.array(p[k + "foot"], float) * m
            for _ in range(6):  # lift the ankle until the ball and toes clear the floor
                local(s + "UpperLeg", np.eye(3)); before = miss
                limb(s + "UpperLeg", s + "LowerLeg", s + "Foot", foot, np.array(p[k + "knee"], float) * m, 0.055)
                place(s + "Foot", rot(p[k + "pitch"], x * p.get(k + "out", 8))); local(s + "Toes", rot(p[k + "toe"]))
                ball, toe = P[s + "Toes"][1], (P[s + "Toes"] + G[s + "Toes"] @ (self.tip[s + "Toes"] - self.pos[s + "Toes"]))[1]
                if ball < 0.008:
                    foot[1] += 0.009 - ball; miss = before
                else:
                    flat = G[s + "Toes"]
                    for deg in sorted(range(-95, 96, 5), key=abs):  # smallest toe bend that clears it
                        G[s + "Toes"] = flat @ rot(deg)
                        if (P[s + "Toes"] + G[s + "Toes"] @ (self.tip[s + "Toes"] - self.pos[s + "Toes"]))[1] >= 0.004:
                            break
                    break
        return G, P, miss

    def key(self, frame, G, P):
        for b in self.order:
            par = self.parent[b]
            d = G[par].T @ G[b] if par else G[b]
            pb = self.rig.pose.bones[b]; pb.rotation_mode = "QUATERNION"
            q = Matrix((self.rest[b].T @ d @ self.rest[b]).tolist()).to_quaternion()
            if frame and pb.rotation_quaternion.dot(q) < 0:
                q.negate()
            pb.rotation_quaternion = q; pb.keyframe_insert("rotation_quaternion", frame=frame)
            if b == "Hips":
                pb.location = (self.rest[b].T @ (P[b] - self.pos[b])).tolist(); pb.keyframe_insert("location", frame=frame)


def blend(keys):
    """keys: [(second, targets)]. Eases every target between poses; a target left out keeps its last value."""
    full, now = [], dict(BASE)
    for t, p in keys:
        now = {**now, **p}; full.append((t, dict(now)))
    names = set().union(*(k for _, k in full))

    def at(t):
        t = min(max(t, full[0][0]), full[-1][0])
        i = max(j for j, (s, _) in enumerate(full) if s <= t + 1e-9); i = min(i, len(full) - 2)
        (a, A), (b, B_) = full[i], full[i + 1]; k = ease((t - a) / (b - a))
        out = {}
        for n in names:
            x, y = A.get(n, B_.get(n)), B_.get(n, A.get(n))
            out[n] = None if x is None or y is None else tuple(np.array(x, float) * (1 - k) + np.array(y, float) * k) if isinstance(x, tuple) else x * (1 - k) + y * k
        return out
    return at


def gait(speed, period, stance, lift, drag=None, sway=0.03, bob=0.015, drop=0.05, body=None):
    """Feet that stay put on the ground while they carry weight. drag: the leg that is hurt and scraped along."""
    def at(t):
        u = t / period; p = {}
        for s, off in (("l", 0.0), ("r", 0.5)):
            bad = drag == s; hold = stance - 0.10 if bad else stance + (0.06 if drag else 0)
            ph = (u + off) % 1; half = speed * period * hold / 2
            if ph < hold:
                z, y = half - speed * period * ph, 0.0
                roll = max(0, (ph / hold - 0.72) / 0.28); pitch = (10 if bad else 24) * roll ** 2; toe = -pitch
                y = 0.10 * math.sin(math.radians(pitch)) * 0.9
            else:
                k = (ph - hold) / (1 - hold); e = ease(k)
                z = -half + 2 * half * e; top = lift * (0.3 if bad else 1)
                y = top * math.sin(math.pi * k) + 0.016 * (1 - k); pitch = (24 if not bad else 10) * (1 - k) ** 1.5 + (30 if bad else -6) * math.sin(math.pi * k); toe = 0
                y += 0.05 * max(0, math.sin(math.radians(pitch)))
            p[s + "foot"] = (-0.045 + (0.05 if bad else 0), y, z); p[s + "pitch"] = pitch; p[s + "toe"] = toe
        # The body rides over whichever foot is planted.
        over = math.cos(2 * math.pi * (u - stance / 2))
        limp = 0.5 * (1 + math.cos(2 * math.pi * (u - (0.25 if drag == "l" else 0.75)))) if drag else 0
        p["hips"] = (sway * over * (0.6 if drag else 1), -drop - bob * math.cos(4 * math.pi * (u - 0.02)) - 0.045 * limp, 0)
        lean = (1 if drag == "r" else -1) * 9 * limp if drag else 0
        p["turn"] = (5, 7 * sin(u + .02), -3.5 * over - lean * 0.5); p["spine"] = (8, -5 * sin(u), 3 * over + lean); p["chest"] = (9, -7 * sin(u - .04), 3.5 * over)
        p["head"] = (-4 + 4 * sin(2 * u + .1), 7 * sin(u + .15), 9 * sin(u - .12) + 7); p["jaw"] = 11 + 5 * sin(u * 2 + .3)
        if body:
            p.update(body(u))
        return p
    return at


def clips():
    """name -> (seconds, loops, function of time, extra facts)"""
    out = {}

    def add(name, sec, fn, loop=False, **facts):
        out[name] = (sec, loop, fn, facts)

    def once(name, keys, **facts):
        add(name, keys[-1][0], blend(keys), **facts)
    twitch = lambda u, at, w=.03: math.exp(-((u - at) / w) ** 2)

    add("Idle", 4.0, lambda t: (lambda u: dict(
        hips=(0.028 * sin(u), -0.05 - 0.008 * sin(2 * u), 0.012 * sin(u + .2)), turn=(5, 3 * sin(u), -2.5 * sin(u)), spine=(9 + 1.5 * sin(2 * u), 0, 3 * sin(u)),
        chest=(11 + 2.5 * sin(2 * u - .1), 4 * sin(u + .1), 3 * sin(u - .1)), neck=(7, 0, 0),
        head=(-3 + 3 * sin(u + .3) - 9 * twitch(u, .62), 8 * sin(u - .2) + 20 * twitch(u, .6), 12 + 5 * sin(u) - 16 * twitch(u, .63)),
        jaw=9 + 5 * sin(2 * u) + 12 * twitch(u, .64, .05), lhand=(0.05, -0.43, 0.09 + .015 * sin(u)), rhand=(0.07, -0.40, 0.16 + .02 * sin(u + .4)),
        lcurl=30 + 8 * sin(u), rcurl=36 + 10 * sin(2 * u + .3) + 25 * twitch(u, .3), rfoot=(-.02, 0, .07), lfoot=(-.03, 0, -.06)))(t / 4), loop=True)

    reach = lambda u: dict(lhand=(-0.03 + .02 * sin(u), -0.10 + .03 * sin(u + .2), 0.43), rhand=(0.05, -0.30 + .03 * sin(u + .6), 0.28 + .05 * sin(u + .5)),
                           lelbow=(.9, -.6, -.3), relbow=(.8, -.5, -.6), lcurl=22 + 8 * sin(2 * u), rcurl=38, lwrist=-12 + 8 * sin(u), rwrist=18)
    add("Walk", 1.5, gait(0.62, 1.5, .62, .055, body=reach), loop=True, speed=0.62)
    add("Run", 0.72, gait(2.3, 0.72, .36, .17, sway=.018, bob=.025, drop=.085, body=lambda u: dict(
        turn=(12, 9 * sin(u), -3 * math.cos(2 * math.pi * u)), spine=(12, -6 * sin(u), 0), chest=(13, -10 * sin(u - .03), 0), neck=(-4, 0, 0), head=(-20 + 4 * sin(2 * u), 6 * sin(u), 8 * sin(u + .2)),
        jaw=22 + 6 * sin(2 * u), lhand=(0.02, -0.08 - .10 * sin(u), 0.40 - .07 * sin(u)), rhand=(0.02, -0.08 + .10 * sin(u), 0.40 + .07 * sin(u)),
        lelbow=(1, -.5, -.2), relbow=(1, -.5, -.2), lcurl=14, rcurl=14, lwrist=-20, rwrist=-20)), loop=True, speed=2.3)
    for s, name in (("l", "Limp_Left"), ("r", "Limp_Right")):
        add(name, 1.7, gait(0.40, 1.7, .62, .05, drag=s, drop=.065, body=lambda u, s=s: {**reach(u), s + "hand": (0.02, -0.40, 0.14), s + "elbow": (.5, -.2, -1), s + "knee": (-.25, 0, 1)}), loop=True, speed=0.40)

    def crawl(t, sec=1.6, speed=0.38):
        u = t / sec; p = prone(0.0)
        p["hips"] = (0.035 * sin(u), -0.80 + .012 * sin(2 * u), -.42); p["turn"] = (84, 9 * sin(u + .1), 7 * sin(u)); p["spine"] = (-12, 6 * sin(u), 0); p["chest"] = (-24, 8 * sin(u), 0)
        for s, off in (("l", 0), ("r", .5)):
            ph = (u + off) % 1; hold = .6; L = speed * sec * hold
            z = .35 - L * ph / hold if ph < hold else .35 - L + L * ease((ph - hold) / (1 - hold))
            y = .035 if ph < hold else .035 + .10 * math.sin(math.pi * (ph - hold) / (1 - hold))
            p[s + "at"] = ((1 if s == "l" else -1) * (.20 + .05 * math.sin(math.pi * ph)), y, z); p[s + "curl"] = 34 if ph < hold else 12; p[s + "elbow"] = (1, .45, -.3); p[s + "wrist"] = -10; p[s + "flat"] = 1.0 if ph < hold else 1 - .5 * math.sin(math.pi * (ph - hold) / (1 - hold))
        p["head"] = (-28 + 5 * sin(2 * u), 9 * sin(u + .2), 9 * sin(u)); p["jaw"] = 20 + 7 * sin(2 * u)
        p["lfoot"], p["rfoot"] = (-.06, .02, -1.24 + .03 * sin(u)), (-.05, .02, -1.24 - .03 * sin(u))
        return p
    add("Crawl", 1.6, crawl, loop=True, speed=0.38)

    def lie(t):
        u = t / 3; p = prone(0); p["jaw"] = 12 + 3 * sin(u); p["head"] = (-4, 48, 10 + 6 * twitch(u, .5)); p["rcurl"] = 30 + 30 * twitch(u, .45, .04)
        p["chest"] = (-4 + 1.5 * sin(u), 0, 0)
        return p
    add("Lie", 3.0, lie, loop=True)
    p0 = prone(0)
    once("Rise", [
        (0.0, {**p0, "jaw": 12, "head": (-4, 48, 10), "chest": (-4, 0, 0)}),
        (0.5, {"head": (-30, 20, 14), "jaw": 24, "lat": (.27, .03, .22), "rat": (-.25, .03, .18), "lelbow": (.8, 1, -.5), "relbow": (.8, 1, -.5)}),
        (1.15, {"hips": (0, -.60, -.42), "turn": (86, 0, 0), "spine": (-6, 0, 4), "chest": (-14, 0, 6), "head": (-34, 4, -8), 
                "lat": (.24, .035, .12), "rat": (-.24, .035, .10), "lfoot": (-.04, .03, -.68), "rfoot": (-.05, .03, -.72), "lknee": (.1, -.6, 1), "rknee": (.1, -.6, 1), "lpitch": 78, "rpitch": 80}),
        (1.8, {"hips": (.03, -.50, -.32), "turn": (76, -6, 0), "spine": (10, 0, 0), "chest": (4, 0, 0), "head": (-30, -6, 12), "rfoot": (-.03, .02, .02), "rpitch": 4, "rknee": (.3, .5, 1),
               "lfoot": (-.03, .06, -.62), "lpitch": 62, "lknee": (.1, -.6, 1), "lat": (.24, .04, .20), "rat": (-.27, .12, .20)}),
        (2.45, {"hips": (.01, -.26, -.10), "turn": (40, 5, -5), "spine": (20, 0, 6), "chest": (14, 0, 0), "head": (-22, 10, 18), "lat": (.27, .48, .30), "rat": (-.27, .52, .24),
                "lfoot": (-.04, .05, -.22), "lpitch": 28, "lknee": (.15, 0, 1), "rknee": (.15, 0, 1), "rfoot": (-.02, 0, .07), "rpitch": 0, "lflat": 0, "rflat": 0, "jaw": 14}),
        (3.0, {"hips": (-.02, -.10, .02), "turn": (14, -3, 4), "spine": (16, 0, -4), "chest": (16, 0, 0), "head": (-12, -8, -6), "lfoot": (-.03, .0, -.06), "lpitch": 0, "lat": (.30, .80, .24), "rat": (-.32, .82, .24), "jaw": 26}),
        (3.5, {"hips": (0, -.05, .0), "turn": (5, 0, 0), "spine": (9, 0, 0), "chest": (11, 1, 0), "neck": (7, 0, 0), "head": (-3, 0, 12), "lat": (.27, .94, .16), "rat": (-.28, .96, .20), "jaw": 9})])

    ready = {"rhand": (.06, -.36, .18), "lhand": (.05, -.30, .26), "rfoot": (-.02, 0, .07), "lfoot": (-.03, 0, -.06), "head": (-6, 0, 8)}
    once("Attack_Right", [
        (0, ready),
        (.36, {"hips": (-.03, -.06, -.05), "turn": (0, -18, 0), "spine": (2, -10, 0), "chest": (-2, -24, 0), "rhand": (.20, .26, -.06), "relbow": (1, .2, -.8), "rcurl": 16, "rwrist": -30, "lhand": (.02, -.16, .36), "head": (-6, 26, -6), "jaw": 18}),
        (.56, {"hips": (.02, -.10, .11), "turn": (9, 12, 0), "spine": (7, 10, 0), "chest": (8, 24, 0), "rhand": (-.12, .02, .46), "relbow": (1, .1, 0), "rcurl": 30, "rwrist": 25, "lhand": (.16, -.34, .02), "rfoot": (-.02, 0, .24), "head": (-16, -18, 0), "jaw": 32}),
        (.74, {"rhand": (-.30, -.32, .22), "chest": (12, 30, 0), "head": (-14, -20, 6), "hips": (.03, -.11, .12)}),
        (1.3, {**BASE, **ready})], lands=0.54)
    once("Attack_Both", [
        (0, ready),
        (.40, {"hips": (0, -.08, -.07), "turn": (-2, 0, 0), "spine": (-4, 0, 0), "chest": (-12, 0, 0), "lhand": (.14, .30, .04), "rhand": (.14, .32, .02), "lelbow": (1, .1, -.5), "relbow": (1, .1, -.5), "lcurl": 12, "rcurl": 12, "lwrist": -30, "rwrist": -30, "head": (6, 0, 0), "jaw": 30}),
        (.62, {"hips": (0, -.13, .16), "turn": (11, 0, 0), "spine": (9, 0, 0), "chest": (10, 0, 0), "lhand": (-.05, .02, .47), "rhand": (-.05, .03, .47), "lcurl": 24, "rcurl": 24, "lwrist": 5, "rwrist": 5, "lfoot": (-.02, 0, .25), "head": (-26, 0, 0), "jaw": 34}),
        (.85, {"lhand": (-.07, -.10, .30), "rhand": (-.07, -.08, .30), "lcurl": 58, "rcurl": 58, "hips": (0, -.13, .12)}),
        (1.5, {**BASE, **ready})], lands=0.60)
    hold = {"lhand": (-.06, -.02, .38), "rhand": (-.06, -.02, .38), "lelbow": (1, -.3, -.3), "relbow": (1, -.3, -.3), "lcurl": 50, "rcurl": 50}
    once("Bite", [
        (0, {**ready, **hold}), (.42, {"hips": (0, -.07, -.03), "chest": (-4, 0, 0), "neck": (-10, 0, 0), "head": (-26, 8, 14), "jaw": 40}),
        (.66, {"hips": (0, -.11, .13), "turn": (12, 0, 0), "spine": (10, 0, 0), "chest": (10, 0, 0), "neck": (20, 0, 0), "head": (-22, 0, 18), "jaw": 34, "lhand": (-.05, -.06, .24), "rhand": (-.05, -.06, .24)}),
        (.74, {"jaw": -4}), (.92, {"head": (-14, 22, 16)}), (1.08, {"head": (-16, -22, 20)}), (1.24, {"head": (-12, 18, 14)}),
        (1.45, {"neck": (-8, 0, 0), "head": (-24, -14, 4), "chest": (4, 0, 0), "jaw": 12}), (1.9, {**BASE, **ready})], lands=0.72)
    smash = {"lhand": (.0, .36, .10), "rhand": (.0, .36, .10)}
    once("Attack_Tool", [  # overhead swing with something in the right hand
        (0, {**ready, "rcurl": 85}), (.45, {"hips": (-.02, -.07, -.06), "chest": (-14, -18, 0), "spine": (-4, -6, 0), "rhand": (.05, .38, -.04), "relbow": (.8, .6, -.5), "head": (2, 14, 0), "jaw": 26, "lhand": (.02, -.12, .36)}),
        (.64, {"hips": (.0, -.13, .12), "turn": (16, 8, 0), "spine": (16, 6, 0), "chest": (20, 16, 0), "rhand": (-.08, -.14, .44), "relbow": (1, -.2, 0), "rfoot": (-.02, 0, .24), "head": (-20, -12, 0), "lhand": (.16, -.36, -.02)}),
        (.80, {"rhand": (-.12, -.36, .26)}), (1.45, {**BASE, **ready, "rcurl": 85})], lands=0.62)
    once("Throw", [
        (0, {**ready, "rcurl": 75}), (.55, {"hips": (-.04, -.07, -.09), "turn": (-4, -28, 0), "chest": (-10, -34, 0), "rhand": (.20, .24, -.22), "relbow": (1, 0, -.6), "lhand": (-.02, .02, .44), "head": (-4, 48, 0), "jaw": 16, "rcurl": 75}),
        (.78, {"hips": (.02, -.10, .10), "turn": (12, 14, 0), "chest": (14, 22, 0), "spine": (12, 6, 0), "rhand": (-.02, .10, .46), "rcurl": 8, "rwrist": 20, "lfoot": (-.03, 0, .20), "lhand": (.14, -.34, -.04), "head": (-16, -22, 0), "jaw": 30}),
        (.98, {"rhand": (-.26, -.28, .28)}), (1.6, {**BASE, **ready})], lands=0.74)
    once("Scream", [
        (0, {}), (.45, {"hips": (0, -.11, .02), "turn": (12, 0, 0), "spine": (16, 0, 0), "chest": (16, 0, 0), "head": (10, 0, 0), "lhand": (.06, -.34, .16), "rhand": (.06, -.34, .16), "jaw": 4}),
        (.80, {"hips": (0, -.05, -.02), "turn": (-2, 0, 0), "spine": (-8, 0, 0), "chest": (-16, 0, 0), "neck": (-6, 0, 0), "head": (-22, 0, 0), "jaw": 44, "lhand": (.28, -.26, -.08), "rhand": (.28, -.26, -.08), "lcurl": 48, "rcurl": 48, "lshrug": 8, "rshrug": 8}),
        (1.0, {"head": (-24, 9, 6)}), (1.2, {"head": (-22, -9, -6)}), (1.4, {"head": (-25, 8, 5)}), (1.65, {"head": (-20, 0, 0), "jaw": 40}), (2.3, dict(BASE))])

    def laugh(t):
        u = t / 2.4; k = math.sin(math.pi * u) ** .5; h = abs(math.sin(2 * math.pi * 3.2 * t)) * k
        return dict(hips=(0, -.05 - .018 * h, 0), spine=(7 - 6 * k + 4 * h, 0, 0), chest=(9 - 16 * k + 8 * h, 6 * sin(u), 0), neck=(6 - 8 * k, 0, 0), head=(-8 - 12 * k + 5 * h, 14 * sin(u), 16 * k),
                    jaw=8 + k * (16 + 12 * h), lshrug=12 * h, rshrug=12 * h, lhand=(.05, -.40 + .03 * h, .14), rhand=(-.02, -.28 + .03 * h, .25), rcurl=45)
    add("Laugh", 2.4, laugh)
    once("Hit", [(0, {}), (.10, {"hips": (0, -.07, -.05), "turn": (-4, 12, 0), "spine": (-6, 8, 6), "chest": (-10, 18, 8), "head": (-16, 30, 16), "jaw": 24, "lhand": (.14, -.30, .12), "rhand": (.20, -.30, .06)}), (.26, {"head": (6, 12, -6), "chest": (10, 8, 0)}), (.60, dict(BASE))])
    once("Stagger", [(0, {}), (.16, {"hips": (.02, -.08, -.12), "turn": (-10, 10, 4), "spine": (-8, 6, 0), "chest": (-12, 10, 0), "head": (12, 10, 10), "lhand": (.28, -.16, .16), "rhand": (.28, -.10, .12), "jaw": 24, "rfoot": (-.02, .07, -.12)}),
                     (.34, {"hips": (-.01, -.12, -.24), "rfoot": (.02, 0, -.34)}), (.60, {"hips": (.0, -.10, -.26), "turn": (10, -4, -4), "spine": (14, 0, 0), "chest": (14, 0, 0), "head": (-10, -8, 0), "lfoot": (.0, .06, -.18)}),
                     (.80, {"lfoot": (.0, 0, -.30)}), (1.2, {**BASE, "hips": (0, -.045, -.30), "lfoot": (0, 0, -.30), "rfoot": (0, 0, -.30)})], moves=-0.30)
    once("Death_Forward", [(0, {}), (.25, {"hips": (0, -.14, .03), "turn": (10, 0, 4), "spine": (14, 0, 0), "chest": (10, 0, 6), "head": (14, 8, 14), "jaw": 22, "lknee": (.1, 0, 1), "rknee": (.1, 0, 1)}),
                           (.62, {"hips": (.01, -.47, .05), "turn": (22, 6, 0), "lfoot": (-.04, .05, -.34), "rfoot": (-.04, .05, -.34), "lpitch": 66, "rpitch": 66, "lhand": (.08, -.42, .05), "rhand": (.08, -.42, .05)}),
                           (1.00, {"hips": (0, -.72, .24), "turn": (72, 4, 0), "spine": (2, 0, 0), "chest": (0, 0, 0), "head": (-10, 30, 10), "lfoot": (-.05, .05, -.60), "rfoot": (-.05, .05, -.60), "lpitch": 90, "rpitch": 90, "lhand": (.20, -.14, .24), "rhand": (.22, -.04, .24), "lelbow": (1, .2, .1), "relbow": (1, -.3, .1), "lknee": (.1, -1, .2), "rknee": (.1, -1, .2)}),
                           (1.14, {"hips": (0, -.80, .30), "turn": (88, 2, 0), "head": (-4, 46, 8), "lfoot": (-.05, .03, -.55), "rfoot": (-.05, .03, -.55), "lpitch": 120, "rpitch": 120, "lhand": (.26, -.05, .07), "rhand": (.28, .10, .07)}),
                           (1.24, {"hips": (0, -.785, .30), "turn": (86, 2, 0)}), (1.4, {"hips": (0, -.80, .30), "turn": (88, 2, 0)})])
    once("Death_Back", [(0, {}), (.18, {"hips": (0, -.08, -.10), "turn": (-12, 8, 0), "spine": (-10, 0, 0), "chest": (-12, 8, 0), "head": (-22, 10, 8), "jaw": 30, "lhand": (.24, .02, .26), "rhand": (.26, .08, .22)}),
                        (.50, {"hips": (0, -.42, -.34), "turn": (-42, 4, 0), "spine": (4, 0, 0), "chest": (4, 0, 0), "head": (16, 0, 0), "lfoot": (-.02, .02, .06), "rfoot": (-.02, .04, .10), "lpitch": -12, "rpitch": -18}),
                        (.78, {"hips": (0, -.81, -.52), "turn": (-84, 0, 0), "spine": (0, 0, 0), "chest": (2, 0, 0), "neck": (0, 0, 0), "head": (-4, 0, 0), "lfoot": (.02, .02, .28), "rfoot": (.0, .02, .24), "lpitch": -50, "rpitch": -44, "lhand": (.30, -.12, .04), "rhand": (.32, .02, .04), "lknee": (.3, 1, .3), "rknee": (.3, 1, .3)}),
                        (.88, {"hips": (0, -.795, -.52), "head": (8, 0, 0)}), (1.1, {"hips": (0, -.81, -.52), "turn": (-87, 0, 0), "head": (-2, 34, 0), "jaw": 20}), (1.4, {"lcurl": 40, "rcurl": 44})])
    base = crawl(0.0)
    once("Floor_Reach", [(0, base), (.35, {"rat": (-.22, .16, .28), "rflat": .3, "chest": (-34, -10, 0), "head": (-36, 0, 0), "rcurl": 8, "jaw": 26}), (.58, {"rat": (-.14, .08, .34), "chest": (-26, 16, 0), "rwrist": -5, "jaw": 34}),
                         (.72, {"rcurl": 74}), (1.15, {"rat": (-.15, .09, .24), "head": (-24, 6, 10)}), (1.6, base)], lands=0.66)

    def eat(t):
        u = t / 2.4; dig = .5 + .5 * sin(u * 2); tug = twitch(u, .55, .07)
        return dict(hips=(0, -.47, -.05), turn=(26, 0, 0), spine=(24, 3 * sin(u), 0), chest=(22 - 10 * tug, 4 * sin(u * 2), 0), neck=(14, 0, 0), head=(6 - 24 * tug, 10 * sin(u), 8 * sin(u * 2)), jaw=8 + 20 * abs(math.sin(2 * math.pi * 3 * u)),
                    lfoot=(-.02, .05, -.34), rfoot=(-.02, .05, -.34), lpitch=66, rpitch=66, lat=(.12, .16 + .08 * dig + .18 * tug, .37 - .1 * tug), rat=(-.12, .16 + .08 * (1 - dig) + .18 * tug, .37 - .1 * tug), lelbow=(1, .2, -.4), relbow=(1, .2, -.4), lcurl=35 + 30 * dig, rcurl=65 - 30 * dig)
    add("Eat", 2.4, eat, loop=True)
    return out


def prone(_):
    """Face down on the floor."""
    return dict(hips=(0, -.80, -.42), turn=(88, 0, 0), spine=(-2, 0, 0), chest=(-4, 0, 0), neck=(-4, 0, 0), head=(-6, 46, 0), jaw=12,
                lat=(.34, .035, .22), rat=(-.33, .035, .34), lelbow=(1, .5, -.2), relbow=(1, .5, -.2), lcurl=16, rcurl=16, lwrist=0, rwrist=0, lflat=1, rflat=1,
                lfoot=(-.05, .02, -1.26), rfoot=(-.03, .02, -1.25), lpitch=150, rpitch=146, lknee=(.2, -1, 0), rknee=(.2, -1, 0))


def make(rig):
    """Bake every clip onto the rig. Returns the facts a game needs about each."""
    body, facts = Body(rig), {}
    bpy.context.scene.render.fps = FPS
    rig.animation_data_create()
    for name, (sec, loop, fn, extra) in clips().items():
        act = bpy.data.actions.new(name); act.use_fake_user = True
        rig.animation_data.action = act
        n = round(sec * FPS); worst = 0; low = 9
        for i in range(n + 1):
            G, P, miss = body.solve(fn((i % n if loop else i) / FPS * sec * FPS / n))
            worst = max(worst, miss); body.key(i, G, P)
            low = min(low, min((P[b] + G[b] @ (body.tip[b] - body.pos[b]))[1] for b in body.order if b != "Root"))
        facts[name] = {"seconds": round(n / FPS, 3), "loops": loop, **extra, "_miss": round(worst, 3), "_low": round(float(low), 3)}
        track = rig.animation_data.nla_tracks.new(); track.name = name
        track.strips.new(name, 0, act).name = name; track.mute = True
    rig.animation_data.action = None
    for b in rig.pose.bones:
        b.matrix_basis.identity()
    return facts
