"""Rough synthesized sounds for names nobody has recorded. Run: python3 make_sounds.py
WLSounds only uses these when game/audio/sfx has no file of the same name."""
import os
import wave
import numpy as np

R = 22050
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "sfx")
rng = np.random.default_rng(3)


def t(s):
    return np.arange(int(R * s)) / R


def low(x, hz):
    f = np.fft.rfft(x)
    k = np.fft.rfftfreq(len(x), 1 / R)
    return np.fft.irfft(f / (1 + (k / hz) ** 4), len(x))


def band(x, a, b):
    return low(x, b) - low(x, a)


def save(name, x, peak=0.8):
    x = x / (np.abs(x).max() + 1e-9) * peak
    n = min(200, len(x) // 4)
    x[-n:] *= np.linspace(1, 0, n)
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(R)
        w.writeframes((x * 32767).astype(np.int16).tobytes())


def hits(length, times, make):
    out = np.zeros(int(R * length))
    for at, loud in times:
        h = make() * loud
        i = int(at * R)
        h = h[: len(out) - i]
        out[i:i + len(h)] += h
    return out


noise = lambda s: rng.standard_normal(int(R * s))
knock = lambda hz, s=.12: np.sin(2 * np.pi * hz * t(s)) * np.exp(-t(s) * 40) + band(noise(s), 300, 2500) * np.exp(-t(s) * 70) * 2
save("door_rattle", hits(.6, [(0, 1), (.09, .7), (.17, .9), (.3, .5)], lambda: knock(rng.uniform(160, 230))))
save("drawer", band(noise(.45), 200, 1400) * np.sin(np.pi * t(.45) / .45) ** .5 + .4 * np.pad(knock(140), (int(.3 * R), 0))[: int(.45 * R)])
save("wood_crack", hits(.8, [(k * .05 + rng.uniform(0, .04), rng.uniform(.4, 1)) for k in range(7)], lambda: knock(rng.uniform(250, 700), .09)))
save("sizzle", band(noise(.9), 3000, 9000) * (0.6 + .4 * rng.random(int(.9 * R))) * np.exp(-t(.9) * 2))
save("can_slosh", hits(.4, [(0, 1), (.14, .6)], lambda: low(noise(.2), 500) * np.sin(np.pi * t(.2) / .2) * 8 + .2 * knock(420, .2)))
save("can_rattle", hits(.4, [(k * .035, rng.uniform(.3, 1)) for k in range(9)], lambda: np.sin(2 * np.pi * rng.uniform(2200, 4200) * t(.05)) * np.exp(-t(.05) * 90)))
s = t(6)
save("siren", np.sin(2 * np.pi * np.cumsum(330 + 260 * np.sin(np.pi * s / 6) ** 1.5) / R) * .6 + np.sin(4 * np.pi * np.cumsum(330 + 260 * np.sin(np.pi * s / 6) ** 1.5) / R) * .25)
b = t(7)
save("blast", low(noise(7), 90) * np.exp(-b * .5) * 6 + band(noise(7), 90, 900) * np.exp(-b * 1.6))
save("line_hum", np.sin(2 * np.pi * 440 * t(1.2)) * .5 + np.sin(2 * np.pi * 350 * t(1.2)) * .5, .3)
save("handset", hits(.3, [(0, 1), (.08, .6)], lambda: knock(330)))
save("wire_snap", np.sin(2 * np.pi * 1300 * t(.3) * (1 - t(.3))) * np.exp(-t(.3) * 18))
save("bang_trap", noise(.5) * np.exp(-t(.5) * 14) + low(noise(.5), 200) * 5 * np.exp(-t(.5) * 9))
