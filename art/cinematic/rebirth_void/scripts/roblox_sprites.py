"""Procedural sprites for the real-time Roblox cinematic (numpy + Pillow; white/greyscale, tinted in Roblox).
python roblox_sprites.py <out_dir>   (refuses to overwrite existing files)"""
import os
import sys

import numpy as np
from PIL import Image

out = sys.argv[1]
rng = np.random.default_rng(5)


def save(name, rgba):
    path = os.path.join(out, name)
    if os.path.exists(path):
        raise SystemExit("refusing to overwrite " + path)
    Image.fromarray(np.clip(rgba * 255, 0, 255).astype(np.uint8), "RGBA").save(path)
    print("WROTE", name, rgba.shape)


def grid(n):
    y, x = np.mgrid[0:n, 0:n] + 0.5
    return (x / n - 0.5) * 2, (y / n - 0.5) * 2


def white(alpha):
    return np.dstack([np.ones_like(alpha)] * 3 + [alpha])


# soft glow: hot centre, long soft falloff (stacks nicely for halos)
x, y = grid(256)
r = np.hypot(x, y)
a = np.exp(-(r / 0.22) ** 2) * 0.75 + np.exp(-(r / 0.55) ** 2) * 0.35
a *= np.clip((1 - r) / 0.15, 0, 1)
save("glow_soft.png", white(np.clip(a, 0, 1)))

# star flare: the first light far away (core, 4 long rays + 4 short, halo)
x, y = grid(512)
r = np.hypot(x, y)
ang = np.arctan2(y, x)
core = np.exp(-(r / 0.05) ** 2)
halo = np.exp(-(r / 0.35) ** 2) * 0.35
rays = np.exp(-(np.abs(np.sin(2 * ang)) * r / 0.012) ** 1.2) * np.exp(-r / 0.55) * 0.9
rays += np.exp(-(np.abs(np.sin(2 * ang + np.pi / 4)) * r / 0.01) ** 1.2) * np.exp(-r / 0.25) * 0.45
a = np.clip(core + halo + rays, 0, 1) * np.clip((1 - r) / 0.1, 0, 1)
save("star_flare.png", white(a))

# thin soft ring (soul merge flashes, shock waves)
x, y = grid(512)
r = np.hypot(x, y)
a = np.exp(-((r - 0.86) / 0.035) ** 2) + 0.35 * np.exp(-((r - 0.86) / 0.12) ** 2)
save("ring_thin.png", white(np.clip(a, 0, 1)))

# column streaks: soft vertical light streaks, tiles vertically (scrolls along a Beam)
w, h = 256, 1024
cols = np.zeros(w)
for _ in range(70):
    c, wid, amp = rng.uniform(0, w), rng.uniform(1.5, 9), rng.uniform(0.25, 1)
    d = np.minimum(np.abs(np.arange(w) - c), w - np.abs(np.arange(w) - c))
    cols += amp * np.exp(-(d / wid) ** 2)
cols = cols / cols.max()
yy = np.arange(h) / h
mod = np.zeros((h, w))
for _ in range(6):   # brightness pulses travelling along the streaks (periodic in y -> tiles)
    k, ph = rng.integers(1, 5), rng.uniform(0, 2 * np.pi, w)
    mod += 0.5 + 0.5 * np.sin(2 * np.pi * k * yy[:, None] + ph[None, :])
mod /= 6
edge = np.sin(np.pi * (np.arange(w) + 0.5) / w) ** 1.5   # soft sides
a = np.clip(cols[None, :] * (0.35 + 0.65 * mod) * edge[None, :] + 0.12 * edge[None, :], 0, 1)
save("column_streaks.png", white(a))

# braided energy strand (power flows along Beams): three twisting threads, tiles along u
w, h = 1024, 128
u = np.arange(w)[None, :] / w
v = (np.arange(h)[:, None] + 0.5) / h * 2 - 1
a = np.zeros((h, w))
for j in range(3):
    centre = 0.55 * np.sin(2 * np.pi * (3 * u + j / 3))
    a += np.exp(-((v - centre) / 0.09) ** 2) * (0.6 + 0.4 * np.cos(2 * np.pi * (3 * u + j / 3)))
a += 0.25 * np.exp(-(v / 0.25) ** 2)
save("energy_braid.png", white(np.clip(a, 0, 1)))

# tiny dust mote
x, y = grid(64)
r = np.hypot(x, y)
save("mote.png", white(np.clip(np.exp(-(r / 0.3) ** 2), 0, 1)))
